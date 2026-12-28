# What's new in StudioSync

The ten newest versions, newest first. The version you have is on **Health > Updates**.

## 0.76.0 (2026-12-27)

**New**
- **Playing together picks the best way by itself.** **Play live together** checks each connection: close collaborators play live, others come in behind them on the beat, and it keeps adjusting while you play. It says **based on connection** so you know why. You can still choose a way yourself under **More**.
- **Record together** gives everyone the same start plan, so each take lands where it was played.
- **Watch your song evolve:** Playback in **History** shows the real waveforms and MIDI notes as the song grows.
- **Feedback** is a button at the top of the window now, for bugs and ideas.
- **Strip or small button:** choose what the floating window shrinks to with the button beside Minimise, also from the strip.

**Better**
- **The strip is much smaller.** It fits its words, stays at the left where the logo is, and on Windows you can drag its right edge. Double-click that edge to fit it again.
- A click anywhere on the slim side bar opens it.
- Distance no longer counts as a problem. It only decides how you hear each other while you play or record together.
- StudioSync's name wears its logo's colours.

**Fixed**
- The strip stays on the screen that shows most of the window, and the window opens again where it was.
- Clips and waveforms no longer flicker while a collaborator drags or records.
- A take recorded as FLAC shows its waveform while it's still being recorded.
- Listening to a take while it's still being recorded catches up at once after the connection stalls.
- Recording behind the beat at fast tempos: you hear the others' takes from their first note. At 180 BPM they could stay silent.
- Playing together **a bar later** no longer dips at each bar line.

## 0.75.0 (2026-12-27)

**New**
- **My mix and Studio mix**: your faders, mutes and solos now stay with you unless you choose the studio mix. Switch on the Mixer or the side bar, and both are kept. Pan and plug-ins are shared on every mix. Songs where you already chose keep your choice.
- **Share my mix** lets everyone try yours live and go back with one press, or makes it the studio mix.
- **Following someone** plays their mix too, or keep your own while you follow.
- **Saved mixes** on the Mixer: name a mix, listen to it, use it as yours or make it the studio mix. The studio mix is saved by itself before anyone replaces it.
- **Cursors show faces.** The picture is the pointer. Names show only when someone starts or does something, or you point at them. **Settings > This computer > Names on cursors** changes that.
- **Clips move live.** When someone drags, trims or fades a clip, everyone sees it glide instead of jumping when they let go.
- **Slim side bar** gives you more room for tracks in REAPER. On Windows, press the arrow beside Dock to shrink StudioSync or bring it back to the same width. You can give it a shortcut, or let it fold by itself: **Settings > This computer > Fold the side panel by itself**.
- **Project** opens on the Mixer on a computer, and on Arrange on a phone.
- **The floating window** shrinks to its own top bar, in the same place, when you click into REAPER and it covers your tracks.

**Fixed**
- **Recording together** now shows a collaborator's waveform as they record. The take used to stay blank until they stopped.

## 0.74.2 (2026-12-26)

**New**
- **Support StudioSync…** in the **⋯** menu opens our Ko-fi page. The first 100 people to donate $10 or more get a lifetime licence for their studio.

## 0.74.1 (2026-12-26)

**New**
- **StudioSync opens on the right** of REAPER the first time, wide enough to use. If you already have it somewhere, it stays there.
- **The Dock button has a menu:** right, left, bottom or its own window. It stays at the top while StudioSync is docked, so you can move it whenever you like.
- **Installers you can download** for Windows and Mac, if you'd rather not paste a command.

**Better**
- StudioSync now says **collaborators** everywhere, also in REAPER's Actions list: **Show collaborators in REAPER**, **Try a collaborator's plug-in** and **Run plug-in on a collaborator**. If you gave one of those a key, set it again.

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
- **Files arrive sooner:** your computer fetches a collaborator's new files at once, also while more keep coming.
- **Letting someone in** no longer makes REAPER wait. If anyone is playing or recording, they come in when you stop.

**Fixed**
- **Sync and exit** says it's safe to close only once your files are really handed over. If one fails, it tells you which and why. It finishes sooner in a studio with many songs.
- **Quit REAPER** saves this song only, and REAPER asks about your other tabs.
- Undoing a cut works in a song that also has a note or a tempo change in it.
- **Opening a song:** what you delete or change while it's still loading stays, and no longer undoes what a collaborator changed of a marker.
- **Drawings, notes and cursors in REAPER** sit exactly where they belong: near the right edge they were up to 17 pixels too far left. A take begun right at a section gets that section's name.
- **Borrowed plug-ins:** a knob you turn on a collaborator's plug-in reaches the song on every computer, also right after you add it. It keeps the song's automation, modulation and wet, never goes over a collaborator's newer change, and isn't lost when a connection drops. Sync and exit waits for it, or says what stays behind. The last turn of a knob always stands, even when the connection drops or messages come late.
- **Arrange page:** in big songs the last tracks now get their waveforms too.
- A tip that lies over a button no longer takes its click.
- A collaborator whose computer clock was wrong no longer stays "recording".
- Voice notes and files that arrive while you play no longer make REAPER wait.

**Safer**
- StudioSync checks that updates and downloads are the real ones before it uses them.
- Changes, invitations and live sound are checked to come from the collaborator they say they come from.
- Taking someone out covers all their computers. Someone who controls your screen reaches the song, the mixer, the MIDI editor and plug-in windows, and nothing else.

## 0.73.0 (2026-12-25)

- **Pre-record ready check:** Before **Record together**, everyone is checked automatically for armed tracks, live audio input, disk space, battery, and delay, with fix steps beside each name.
- **Play arriving recordings early:** Recordings still arriving already play (locked from editing until complete), with takes near your edit cursor arriving first and a **Tell me when it's here** button on anything on its way.
- **Crash take rescue:** If REAPER or a computer stops mid-take, StudioSync offers the recorded audio when you reopen the song, and a collaborator can put it back on its track.
- **Clickable bar links:** Writing `bar 33` in a project's chat creates a link that moves your edit cursor there.
- **Setlist Stage view:** Full-screen dark view with large **Next** and **Back** buttons, keyboard shortcuts, and foot-pedal support.
- **Faster big-song opening:** Large songs open roughly two to three times faster while keeping REAPER responsive in between.
- **Health and export improvements:** Health reports sync conflict copies and REAPER auto-save being off. Exports and end-of-session shared projects keep all tracks when local-only tracks are present, and bounces/stems/practice mixes warn if a required recording is still arriving.

## 0.72.0 (2026-12-25)

- **Voice notes:** Hold the microphone icon beside **Add note** on **Project > Arrange** (or on your phone), speak, and release to pin a voice note on the timeline. Collaborators can play it from the page or over REAPER's tracks. Waits while anyone is recording or offline and sends automatically later.
- **Voice notes as text (optional):** With a speech-to-text program set up and the studio's AI turned on, StudioSync writes out voice notes and lets anyone fix the text.
- **Shutdown and streaming fixes:** Closing REAPER no longer waits on an unresponsive collaborator. Up to 128 recordings can arrive at once (up from 64), and stalled transfers are set aside without stalling REAPER. Extension updated to 1.0.52.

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
- **Home and updates:** Home shows a collaborator's newest change right away, and the page reports when an update failed to arrive.

## 0.70.0 (2026-12-24)

- **See and be seen in REAPER:** Collaborators' playheads, selections, and mouse pointers show across the REAPER window, **Quick draw** draws fading lines while holding a key, sticky notes pin to the timeline, and **What's new** highlights unseen edits with **Next** / **Previous** stepping.
- **Top bar and sync light:** Top bar acts as the window title bar and turns green only when every computer confirms it has everything.
- **Onboarding and diagnostics:** New members can install and join Tailscale from the invitation page, **Check my connection** explains slowness or audio snags in plain words, and everyone's settings and missing plug-ins are checked automatically.
- **Blind take voting and chat:** Vote on takes without knowing whose they are, all equally loud, in **Session > Takes**, and separate per-person and per-group conversations in **Chat**.
- **Performance and guests:** Undo and History no longer freeze REAPER in rooms with thousands of changes. Public-link guests use roughly a tenth of the bandwidth, stay aligned after stalls, and keep working if the page closes. Updates now arrive through ReaPack from GitHub.
- **Sync and undo fixes:** Fixed rapid fader moves, deleted-take leftovers, stuck outgoing counts, Hop knob snap-backs, split undos, automated plug-in knob false edits, and Drive sync on large histories.
