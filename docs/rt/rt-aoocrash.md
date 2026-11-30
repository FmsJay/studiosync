# rt-aoocrash: the Mac's crash in AOO's sink (2026-11-30)

## The crash

StudioSync 0.67.2, extension 1.0.44, REAPER 7.86, macOS arm64 (James's Mac), 02:53:01 local, about two minutes after REAPER restarted;
four computers in Smiley Studios' live audio, the Mac deafened and muted but receiving. `EXC_BAD_ACCESS` at address `0x4419` on CoreAudio's
IO thread: `on_audio` -> `rt_mix`'s `hear` -> `AooSink::process` -> `source_desc::process` -> `source_desc::add_packet` ->
`data_frame_storage::add_frame`.

## The cause (confirmed from the report's registers against the 1.0.44 dylib's own code)

`extension/third_party/aoo/aoo/src/packet_buffer.cpp`, `jitter_buffer::find`, the wrapped case's second binary search:

    result = dofind(begin + tail_, begin + data_.capacity());

`data_.capacity()` is `std::vector`'s capacity, not the number of blocks (`capacity()`, which is `data_.size()`). Past the vector's size
lies unconstructed memory, and the search could return a "block" there.

How the report shows it (disassembly of `reaper_studiosync.dylib` 1.0.44, UUID c3e15c4d, with capstone):
- the crash is `ldrsh w9, [x8, #6]` in `add_frame`, reading `head->frame_index` with `head = 0x4413`: the block's frame storage was in its
  linked-list form (its count read as 7 or more) with a garbage head;
- `find`'s last loop is the one that bounds its range with `ldr x8, [x11, #0x18]`, the vector's end-of-capacity pointer; its leftover
  registers say the last element it probed held sequence 0 (no block in use can: the stream was at 17426) and the element after it, the
  block it returned (`x12 == x22`, the block `add_frame` wrote into), held the packet's sequence: garbage past the blocks in use.

When it bites: a jitter buffer holding 10 or more blocks (the binary search), its ring wrapped (almost always), and a vector whose capacity
is over its size. StudioSync's adaptive buffer makes that common: every grow or shrink (`size_sink`: `setLatency`/`setBufferSize` ->
`reset_sources` -> `jitter_buffer::resize`) leaves spare capacity (libc++ doubles on growth, MSVC grows 1.5x, a shrink keeps it). Then
any packet whose sequence matches what the spare memory happens to hold is written through it. The Mac was the one to hit it: over
Tailscale and Wi-Fi its buffers are the largest (most blocks, so the binary search) and resize the most, and four computers meant nine
sinks there resizing together. Why its spare memory held sequence-like numbers isn't known (likely freed buffers of the same kind reused
by the allocator); the head `0x4413` (17427) is itself one, the stream then at 17426.

**Other platforms**: the same code runs on Windows and Linux, so they can hit it too; it's luck of what the spare memory holds. Nothing in
1.0.44 introduced it (AOO is as vendored on 11-19), so 1.0.43 and earlier have it.

## The fix

AOO (vendored; each change marked `// StudioSync:`, listed in extension/third_party/README.md):
- `packet_buffer.cpp` `jitter_buffer::find`: `capacity()` instead of `data_.capacity()`. The root cause.
- `sink.cpp` `Sink::handle_data_packet` (the network thread, before anything is allocated): every count and size a data packet carries is
  checked: channel >= 0; 0 <= frame count <= 256 (the storage's limit); 0 <= total <= 64 KiB (the audio thread allocas it; an Opus block
  is under 1 KiB); frames iff a total; frame index < frame count; 0 < frame size <= total and <= AOO_MAX_PACKET_SIZE (4096, the frame
  allocator's limit: over it, it threw on the network thread, uncaught); stream-message size in [4, total] or 0. A packet that fails is
  dropped with `kAooErrorBadFormat`. An empty block's OSC form (frame count 1, total 0) is read as 0 frames.
- `sink.cpp` the binary form: the time stamp's 8 bytes are size-checked like the other fields.
- `sink.cpp` `source_desc::add_packet` (the audio thread): a frame whose frame count or total disagrees with its block's first frame is
  dropped (it would index past the block's storage).
- `data_frame.cpp/.hpp`, `packet_buffer.hpp`: `copy_frames` copies only when the frames fill the block's size exactly (frames each within
  the total could add up past it: a write past the audio thread's alloca); `try_decode_block` drops the block otherwise (counted as AOO's
  dropped block).
- `sink.cpp` `try_decode_block`: a block that decodes shorter than its format (a PCM payload cut short) gives silence, not stale stack
  memory (the test heard 1e16 from it). The stream-message loop checks each 8-byte header against the block too.

StudioSync (`extension/rtaudio.cpp`):
- A sink answering `kAooErrorBadFormat` (direct, through the merge, or relayed) counts as a reject in `StudioSync_LiveAudioStatus`:
  `rejected` goes up, `last_reject` says "an audio packet whose sizes don't add up (dropped)" (or "a relayed audio packet ..."),
  `last_reject_from` names the sender. A frame dropped on the audio thread (disagreeing with its block) isn't counted there; AOO logs it.
- `pause_audio` waits for an audio callback in flight to finish with no time limit (it gave up after 200 ms, and the reconfigure then freed
  sinks that callback could still be inside). Every sink lifetime change (drop_slot, Sink::setup) happens under that pause; everything
  else the send and receive threads do to a sink is AOO's own locked or lock-free paths.

## The test: tests/aoocrash_test.cpp

`tests\build_aoocrash_test.cmd` (and a step in each CI job of .github/workflows/extension.yml). One AOO source streams PCM to one AOO sink;
the main thread is the network (`handleMessage`), another thread processes the sink, lock-step one block at a time (every run the same).
1. The crash: the sink's buffer grows (`setBufferSize`, as the adaptive buffer does) while the test's `operator new` fills new memory with
   the sequence number 1000; the stream then reaches sequence 1000.
2. Malformed packets built from a real packet's header: a frame index past its count, a total the audio thread would alloca, a frame over
   4096 bytes, a frame count over 256, frames with a size but no count, a cut-off time stamp (all refused with `kAooErrorBadFormat`);
   frames adding up past their block's size and a frame disagreeing with its block (taken in, then dropped on the audio thread). The
   stream must play on at its level (DC 0.5, not silence nor garbage).
3. A format change mid-stream (2 channels, 128-sample blocks): the new stream plays.

Before the fix (the 1.0.44 AOO library): part 1 crashes with an access violation (0xC0000005) when the packet with sequence 1000 arrives,
deterministically. With part 1's poison off, part 2 fails its first three checks and then the process dies (0xC0000409) on the 4100-byte
frame: AOO's frame allocator throws on the network thread. After: `aoocrash_test: fails 0`. tests/rtaudio_test.cpp and
tests/nat_audio_test.cpp still pass (`fails 0`).

ASan: not run. VS 2019 Build Tools on JAMES-MAIN don't have its runtime (`clang_rt.asan_dynamic_runtime_thunk-x86_64.lib`); and the
poisoning `operator new` part 1 needs can't sit under ASan's allocator anyway.

## Untested

- Not run on the Mac or Linux here; the CI steps run the test on both at the next push (libc++ grows vectors 2x, so part 1's spare
  capacity is there too).
- No live run (James runs them after release).

## Review later (security)

- The 64 KiB total and 256-frame limits are StudioSync's, chosen for Opus streams; a future PCM or stream-message use with bigger
  blocks would need them raised (and the audio thread's alloca of the total looked at).
- AOO's OSC `/start` path (formats, metadata) wasn't audited here beyond what the test's format change exercises.
