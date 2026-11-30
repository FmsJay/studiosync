// The 2026-11-30 Mac crash in AOO's sink (docs/rt/rt-aoocrash.md): one AOO source streams PCM to one AOO sink; the test's main thread is
// the network (handleMessage) and another thread is the audio thread (process), lock-step one block at a time, so every run is the same.
//  1. The crash itself: the sink's jitter buffer grows (setBufferSize, as the adaptive buffer does) and the vector's spare capacity holds
//     garbage (this test's operator new fills it with POISON, the stream's sequence number to come). AOO's lookup searched up to the
//     vector's capacity, found the garbage "block" for that packet and wrote the frame through its garbage list: an access violation
//     before the fix, the stream playing on after it.
//  2. Malformed packets from the network, built from a real data packet's header: a frame index past its count, a total size the audio
//     thread would alloca, a frame over AOO's packet size (an uncaught throw on the network thread before), frames that add up past their
//     block, a frame that disagrees with its block, a cut-off time stamp. Each is refused (kAooErrorBadFormat, which rtaudio counts as a
//     reject) or dropped, and the stream plays on.
//  3. A format change mid-stream (2 channels, another block size), the sink still processing: it plays the new stream.
// Build and run: tests\build_aoocrash_test.cmd (macOS/Linux: the CI's line in .github/workflows/extension.yml). GPL-3.0-or-later.
#define AOO_NET 0
#define AOO_USE_OPUS 1
#define AOO_USE_IPV6 0
#define AOO_SAMPLE_SIZE 32
#define AOO_MAX_PACKET_SIZE 4096
#ifdef _WIN32
#define NOMINMAX
#include <winsock2.h>
#include <ws2tcpip.h>
#else
#include <arpa/inet.h>
#include <netinet/in.h>
#endif
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <new>
#include <thread>
#include <vector>
#include "aoo.h"
#include "aoo_sink.hpp"
#include "aoo_source.hpp"
#include "codec/aoo_pcm.h"

// Fresh memory filled with POISON while g_poison is set: each 4-byte word reads as sequence POISON, frame count POISON (the list form),
// and frame pointers that point nowhere. Even, so the bitset says "frame 0 not here"; under 65536, so received_frames reads 0.
static const uint32_t POISON = 1000;
static std::atomic<bool> g_poison{ false };
void *operator new(size_t n)
{
  void *p = malloc(n ? n : 1);
  if (!p) throw std::bad_alloc();
  if (g_poison.load()) for (size_t i = 0; i < n / 4; ++i) ((uint32_t *)p)[i] = POISON;
  return p;
}
void operator delete(void *p) noexcept { free(p); }
void operator delete(void *p, size_t) noexcept { free(p); }

static int fails = 0;
static void check(bool ok, const char *what) { printf("%s %s\n", ok ? "  ok  " : "  FAIL", what); fflush(stdout); if (!ok) ++fails; }

static const int SR = 48000, LEN = 64;
static AooSource *g_src = nullptr;
static AooSink *g_sink = nullptr;
static sockaddr_in g_src_addr{}, g_sink_addr{};
static std::vector<unsigned char> g_last; // (the newest binary data packet the source sent: the malformed ones' template)
static int32_t g_last_seq = -1;

static int32_t be32(const unsigned char *b) { return (int32_t)((uint32_t)b[0] << 24 | (uint32_t)b[1] << 16 | (uint32_t)b[2] << 8 | b[3]); }
static void put32(std::vector<unsigned char> &v, uint32_t x) { for (int i = 3; i >= 0; --i) v.push_back((unsigned char)(x >> (8 * i))); }
static void put16(std::vector<unsigned char> &v, uint16_t x) { v.push_back((unsigned char)(x >> 8)); v.push_back((unsigned char)x); }

static AooInt32 AOO_CALL to_sink(void *, const AooByte *d, AooInt32 n, const void *, AooAddrSize, AooFlag)
{
  AooMsgType type; AooId id; AooInt32 onset;
  if (aoo_parsePattern(d, n, &type, &id, &onset) == kAooOk && (d[0] & kAooBinMsgDomainBit) && n >= onset + 12) {
    g_last.assign(d, d + n);
    g_last_seq = be32(d + onset + 4);
  }
  g_sink->handleMessage(d, n, &g_src_addr, sizeof(g_src_addr));
  return n;
}
static AooInt32 AOO_CALL to_source(void *, const AooByte *d, AooInt32 n, const void *, AooAddrSize, AooFlag)
{
  g_src->handleMessage(d, n, &g_sink_addr, sizeof(g_sink_addr));
  return n;
}

// The audio thread: one process per block the main thread lets through (made), lock-step.
static std::atomic<long long> g_made{ 0 }, g_done{ 0 };
static std::atomic<bool> g_quit{ false };
static std::atomic<int> g_sink_nch{ 1 };
static float g_peak = 0; // (the last block's output peak; read by the main thread between blocks)
static void audio_thread()
{
  std::vector<float> b0(LEN), b1(LEN);
  AooSample *out[2] = { b0.data(), b1.data() };
  AooNtpTime t = aoo_getCurrentNtpTime();
  while (!g_quit.load()) {
    if (g_done.load() >= g_made.load()) { std::this_thread::yield(); continue; }
    g_sink->process(out, LEN, t, nullptr, nullptr);
    float pk = 0;
    for (int c = 0; c < g_sink_nch.load(); ++c) for (int k = 0; k < LEN; ++k) pk = std::fmax(pk, std::fabs(out[c][k]));
    g_peak = pk;
    t += (AooNtpTime)((double)LEN / SR * 4294967296.0);
    g_done.fetch_add(1);
  }
}

static int g_nch = 1;
static AooNtpTime g_st = 0; // (main sets it to now)
// One block: the source sends it (and whatever else it has), the sink answers, then the audio thread processes once.
static void block(int len = LEN)
{
  std::vector<float> s0(len, 0.5f), s1(len, 0.5f); // (DC: the level heard says the stream plays)
  AooSample *in[2] = { s0.data(), s1.data() };
  g_src->process(in, len, g_st);
  g_st += (AooNtpTime)((double)len / SR * 4294967296.0);
  g_src->send(to_sink, nullptr);
  g_sink->send(to_source, nullptr);
  g_made.fetch_add(1);
  while (g_done.load() < g_made.load()) std::this_thread::yield();
}
static float level_over(int n) { float pk = 0; for (int i = 0; i < n; ++i) { block(); pk = std::fmax(pk, g_peak); } printf("  (peak %g at sequence %d)\n", pk, (int)g_last_seq); return pk; }
static bool dc(float pk) { return pk > 0.45f && pk < 0.55f; } // (the DC sent, not silence nor garbage)

// A data packet as the source's own, from g_last's header: stream id and channel kept, the given sequence, sizes and payload.
static AooError send_data(int32_t seq, uint8_t flags, bool frames, uint32_t total, uint16_t nframes, uint16_t frame, size_t size)
{
  AooMsgType type; AooId id; AooInt32 onset;
  if (g_last.empty() || aoo_parsePattern(g_last.data(), (AooInt32)g_last.size(), &type, &id, &onset) != kAooOk) return kAooErrorInternal;
  std::vector<unsigned char> m(g_last.begin(), g_last.begin() + onset);
  m.insert(m.end(), g_last.begin() + onset, g_last.begin() + onset + 4); // (stream id)
  put32(m, (uint32_t)seq);
  m.push_back(g_last[onset + 8]); // (channel)
  m.push_back((unsigned char)(flags | (frames ? kAooBinMsgDataFrames : 0)));
  put16(m, (uint16_t)size);
  if (frames) { put32(m, total); put16(m, nframes); put16(m, frame); }
  m.resize(m.size() + size, 0);
  return g_sink->handleMessage(m.data(), (AooInt32)m.size(), &g_src_addr, sizeof(g_src_addr));
}

static void setup_source(int nch, int blocksize)
{
  g_src->setup(nch, SR, LEN, kAooFixedBlockSize); // (REAPER's block stays LEN; the stream's own block size is the format's: AOO reblocks)
  AooFormatPcm f;
  AooFormatPcm_init(&f, nch, SR, blocksize, kAooPcmFloat32);
  g_src->setFormat(f.header);
}

int main()
{
#ifdef _WIN32
  setvbuf(stdout, nullptr, _IONBF, 0);
#endif
  aoo_initialize(nullptr);
  g_st = aoo_getCurrentNtpTime();
  g_src_addr.sin_family = g_sink_addr.sin_family = AF_INET;
  g_src_addr.sin_addr.s_addr = g_sink_addr.sin_addr.s_addr = htonl(0x7f000001);
  g_src_addr.sin_port = htons(41000);
  g_sink_addr.sin_port = htons(42000);
  g_src = AooSource_new(1);
  g_sink = AooSink_new(7);
  g_sink->setup(2, SR, LEN, kAooFixedBlockSize);
  g_sink->setLatency(0.06); // (45 blocks of 64 samples)
  g_sink->setBufferSize(0.0627); // (48: room over the latency, as size_sink's CAP_HEAD)
  setup_source(1, LEN);
  AooEndpoint ep = { &g_sink_addr, (AooAddrSize)sizeof(g_sink_addr), 7 };
  g_src->addSink(ep, kAooTrue);
  g_src->startStream(0, nullptr);
  std::thread at(audio_thread);

  printf("1. the jitter buffer grows, its spare capacity garbage; the packet whose sequence the garbage reads as arrives\n");
  while (g_last_seq < 300) block();
  check(dc(level_over(100)), "the stream plays (DC 0.5 heard)");
  g_poison = true;
  g_sink->setBufferSize(0.07); // (53 blocks: the vector grows past its 48, its capacity further, and the new memory is poison)
  g_poison = false;
  while (g_last_seq < (int32_t)POISON + 50) block(); // (crashed here, at sequence POISON, before the fix)
  check(true, "the sink took the packet whose sequence matches the garbage past its blocks (no crash)");
  check(dc(level_over(100)), "and plays on");

  printf("2. malformed packets while the audio thread processes\n");
  const int32_t s = g_last_seq + 3; // (ahead of the stream: its own packet for s comes after and must still play)
  check(send_data(s, 0, true, 200, 2, 5, 100) == kAooErrorBadFormat, "a frame index past its frame count is refused");
  check(send_data(s, 0, true, 0x7ffffff0u, 2, 0, 100) == kAooErrorBadFormat, "a total size the audio thread would alloca is refused");
  check(send_data(s, 0, true, 0x7ffffff0u, 2, 1, 100) == kAooErrorBadFormat, "  (its second frame too)");
  check(send_data(s, 0, false, 0, 0, 0, 4100) == kAooErrorBadFormat, "a frame over AOO's packet size is refused (it threw on the network thread)");
  check(send_data(s, 0, true, 100, 300, 0, 100) == kAooErrorBadFormat, "a frame count over the storage's limit is refused");
  check(send_data(s, 0, true, 50, 0, 0, 50) == kAooErrorBadFormat, "frames with a size but a frame count of 0 are refused");
  check(send_data(s, kAooBinMsgDataTimeStamp, false, 0, 0, 0, 0) == kAooErrorBadFormat, "a time stamp cut off at the end is refused");
  check(send_data(s + 1, 0, true, 100, 2, 0, 100) == kAooOk && send_data(s + 1, 0, true, 100, 2, 1, 100) == kAooOk,
        "frames adding up past their block's size are taken in (each fits) ...");
  check(send_data(s + 2, 0, true, 100, 1, 0, 100) == kAooOk && send_data(s + 2, 0, true, 400, 7, 6, 100) == kAooOk,
        "a frame disagreeing with its block's count is taken in ...");
  check(dc(level_over(200)), "... and dropped on the audio thread: no crash, the stream plays on");

  printf("3. a format change mid-stream (2 channels, 128-sample blocks), the sink processing\n");
  setup_source(2, 128);
  g_sink_nch = 2;
  float pk = 0;
  for (int i = 0; i < 400; ++i) { block(); if (i >= 200) pk = std::fmax(pk, g_peak); }
  check(dc(pk), "the new stream plays");

  g_quit = true;
  at.join();
  AooSource_free(g_src);
  AooSink_free(g_sink);
  printf("aoocrash_test: fails %d\n", fails);
  return fails ? 1 : 0;
}
