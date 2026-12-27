# What's new in StudioSync

The ten newest versions, newest first. The version you have is on **Health > Updates**.

## 0.74.0 (2026-12-26)

**New**
- **Report a bug or ask for something:** choose **Report a bug…** or **Request a feature…** in the **⋯** menu. You read what's sent before it goes, by email or on GitHub.
- **Save the last 3 minutes** is one button at the top. It says how much it has kept.
- StudioSync now has its own licence instead of the GPL. You can read it in [LICENSE](LICENSE).

**Better**
- **Plainer names:** side rooms and arrangements are now all **rooms**, with **New room**, **Open** and **Send to main**. Whoever has control is **in control**. Mixes are **Mix**, **Stems** and **Dry stems**.
- **Calmer pages:** one main button on each card, help behind the **?**, and tabs that stay put. Arrange and the Mixer fit small screens and phones better.
- **Big songs:** the first opening of a song with a long history is quicker. On Windows, REAPER opens your songs one at a time, the one in front first.
- **Several songs open:** they share what they ask your computer, so StudioSync does less in the background.
- **Files arrive sooner:** your computer fetches a bandmate's new files at once, also while more keep coming.
- **Letting someone in** no longer makes REAPER wait. If the band is playing or recording, they come in when you stop.

**Fixed**
- **Sync and exit** says it's safe to close only once your files are really handed over. If one fails, it tells you which and why. It finishes sooner in a studio with many songs.
- **Quit REAPER** saves this song only, and REAPER asks about your other tabs.
- Undoing a cut works in a song that also has a note or a tempo change in it.
- **Opening a song:** what you delete or change while it's still loading stays, and no longer undoes what a bandmate changed of a marker.
- **Drawings, notes and cursors in REAPER** sit exactly where they belong: near the right edge they were up to 17 pixels too far left. A take begun right at a section gets that section's name.
- **Borrowed plug-ins:** a knob you turn on a bandmate's plug-in reaches the song on every computer, also right after you add it. It keeps the song's automation, modulation and wet, never goes over a bandmate's newer change, and isn't lost when a connection drops. Sync and exit waits for it, or says what stays behind. The last turn of a knob always stands, even when the connection drops or messages come late.
- **Arrange page:** in big songs the last tracks now get their waveforms too.
- A tip that lies over a button no longer takes its click.
- A bandmate whose computer clock was wrong no longer stays "recording".
- Voice notes and files that arrive while you play no longer make REAPER wait.

**Safer**
- StudioSync checks that updates and downloads are the real ones before it uses them.
- Changes, invitations and live sound are checked to come from the bandmate they say they come from.
- Taking someone out covers all their computers. Someone who controls your screen reaches the song, the mixer, the MIDI editor and plug-in windows, and nothing else.

## 0.73.0 (2026-12-25)

- **Pre-record ready check:** Before **Record together**, everyone is checked automatically for armed tracks, live audio input, disk space, battery, and delay, with fix steps beside each name.
- **Play arriving recordings early:** Recordings still arriving already play (locked from editing until complete), with takes near your edit cursor arriving first and a **Tell me when it's here** button on anything on its way.
- **Crash take rescue:** If REAPER or a computer stops mid-take, StudioSync offers the recorded audio when you reopen the song, and a bandmate can put it back on its track.
- **Clickable bar links:** Writing `bar 33` in a project's chat creates a link that moves your edit cursor there.
- **Setlist Stage view:** Full-screen dark view with large **Next** and **Back** buttons, keyboard shortcuts, and foot-pedal support.
- **Faster big-song opening:** Large songs open roughly two to three times faster while keeping REAPER responsive in between.
- **Health and export improvements:** Health reports sync conflict copies and REAPER auto-save being off. Exports and end-of-session shared projects keep all tracks when local-only tracks are present, and bounces/stems/practice mixes warn if a required recording is still arriving.

## 0.72.0 (2026-12-25)

- **Voice notes:** Hold the microphone icon beside **Add note** on **Project > Arrange** (or on your phone), speak, and release to pin a voice note on the timeline. Bandmates can play it from the page or over REAPER's tracks. Waits while anyone is recording or offline and sends automatically later.
- **Voice notes as text (optional):** With a speech-to-text program set up and the studio's AI turned on, StudioSync writes out voice notes and lets anyone fix the text.
- **Shutdown and streaming fixes:** Closing REAPER no longer waits on an unresponsive bandmate. Up to 128 recordings can arrive at once (up from 64), and stalled transfers are set aside without stalling REAPER. Extension updated to 1.0.52.

## 0.71.0 (2026-12-25)

- **Simultaneous item edits:** Concurrent splits, moves, stretches, mutes, deletes, or undos on the same item no longer double audio or lose edits; ambiguous splits stay split and notify both people.
- **Recording reliability:** Multiple recordings arrive faster and hold REAPER up less, missing chunks are re-requested within seconds, late-arriving takes play as soon as picked, and takes cut off by a crash are preserved in "Kept takes" instead of being deleted after five minutes.
- **Crash and discard safety:** Unsent recordings recover with audio after a crash, while closing with **Don't save** keeps discarded work gone instead of re-sending it.
- **History and Drive safety:** Google Drive cleanup and 60-day history trimming never delete recordings still needed by saved versions or restored items.
- **UI polish:** Clearer offline/disconnected status lines, one banner under the top bar at a time, chosen display names everywhere, incoming file details in the sync light, tickable to-dos on Home, wider Setlist layout, and **Health > Updates** working with no song open.

## 0.70.1 (2026-12-24)

- **Crash recovery:** Edits made right before a REAPER crash recover and send on reopen, including automated plug-in knobs and loaded sounds. Replaced or deleted plug-in chains are preserved in REAPER's `StudioSync/kept plug-ins` folder.
- **Google Drive sync order:** Newest changes upload first within seconds of restart, changes follow their recordings, and cleanup double-checks before removing a recording.
- **History grouping:** Multi-item actions appear as one expandable row (for example, moving 120 items across 3 tracks), and items restored by REAPER's own Undo appear under **Brought back**.
- **Home and updates:** Home shows a bandmate's newest change right away, and the page reports when an update failed to arrive.

## 0.70.0 (2026-12-24)

- **See and be seen in REAPER:** Bandmates' playheads, selections, and mouse pointers show across the REAPER window, **Quick draw** draws fading lines while holding a key, sticky notes pin to the timeline, and **What's new** highlights unseen edits with **Next** / **Previous** stepping.
- **Top bar and sync light:** Top bar acts as the window title bar and turns green only when every computer confirms it has everything.
- **Onboarding and diagnostics:** New members can install and join Tailscale from the invitation page, **Check my connection** explains slowness or audio snags in plain words, and everyone's settings and missing plug-ins are checked automatically.
- **Blind take voting and chat:** Vote on takes without knowing whose they are, all equally loud, in **Session > Takes**, and separate per-person and per-group conversations in **Chat**.
- **Performance and guests:** Undo and History no longer freeze REAPER in rooms with thousands of changes. Public-link guests use roughly a tenth of the bandwidth, stay aligned after stalls, and keep working if the page closes. Updates now arrive through ReaPack from GitHub.
- **Sync and undo fixes:** Fixed rapid fader moves, deleted-take leftovers, stuck outgoing counts, Hop knob snap-backs, split undos, automated plug-in knob false edits, and Drive sync on large histories.

## 0.69.0 (2026-12-23)

- **Bandmates over REAPER tracks:** Live playheads, cursors, selections, and activity labels drawn right over REAPER's arrange view.
- **Redesigned UI and easier joining:** Simpler, faster pages across the window, and studio joining works without Tailscale.
- **Lossless FLAC streaming takes:** Takes travel compressed as FLAC and save as 24-bit WAV, growing live on bandmates' screens while recording, resuming after dropped connections, and preserving each song's sample rate and recording format.
- **History and recording fixes:** History restores match their preview and undo in one step, count-in length is shared with the song, History holds your selected moment as new edits arrive, and solo recordings stream to bandmates who join mid-take.

## 0.68.0 (2026-12-22)

- **Keep the last few minutes:** Play first and save the last few minutes into the project for yourself or the whole band.
- **Setlists, mix tools, and take inbox:** Shared setlists that open the next song for everyone, automatic rule-based mix feedback notes, per-bandmate pan in monitor mix, minus-one practice mixes, and phone/guest takes waiting in **Session > Takes** until you put them in.
- **Reliability fixes:** Full-review fixes for song/track/take targeting, preventing old copies from overwriting newer work, end-to-end file verification, and restoring render settings. Updated extension to 1.0.48 and Hop plug-in to 0.2.2.

## 0.67.8 (2026-12-01)

- Fixed browser guest take timing alignment, **Public links** off reaching the guest page, first click in screen-share control, window opening directly in strip mode, and live audio starting again by itself when an audio device freezes (extension 1.0.47).

## 0.67.7 (2026-11-30)

- Client review comments now appear in `studio-notes.txt` as soon as they arrive rather than only while a History or Restore page is open.
