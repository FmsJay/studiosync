# StudioSync

(It began as BandSync, which you may still see in a few places: settings saved inside older projects, and folders on computers set up before the rename.)

Record and arrange together in REAPER from different cities, as if you were all working in one project.
Everyone in a room holds the same project: every track, item, lane, MIDI part, plug-in chain, automation envelope and send, kept
identical by mirror sync. Anyone changes what nobody else has claimed, and their changes go to everyone (the studio can pick stricter
rules: a driver, or admins only); collaborators claim the tracks or project sections they work on, one person drives (leads play and
stop for whoever follows them), and History can take back any change, any track, or the whole project. You hear each other live through
StudioSync's own live audio, built in.

StudioSync is Lua ReaScripts plus a small native extension that ReaPack installs with them. The extension draws StudioSync's window (a web
view docked in REAPER), carries the direct link and live audio, and adds the menus. js_ReaScriptAPI and SWS help (drawing needs
js_ReaScriptAPI), and Health says what's off without them. REAPER 7.18 or newer; 7.86 is tested. Computers share project files through a
shared folder (Syncthing recommended), with an optional Google Drive copy; changes and live audio also go straight between computers over
Tailscale.

## Install

Invited by someone? Paste the line from their invitation instead: it joins their studio with everything filled in.
Otherwise, one line for your computer installs REAPER (if you don't have it), StudioSync and everything they need, in about 15 minutes:

- **Windows:** press Start, type *PowerShell*, open it, paste this and press Enter:

  ```powershell
  $f="$env:TEMP\studiosync_install.ps1"; iwr -UseBasicParsing "https://raw.githubusercontent.com/FmsJay/studiosync/main/installer/install_windows.ps1" -OutFile $f; powershell -NoProfile -ExecutionPolicy Bypass -File $f
  ```
- **Mac:** press Cmd+Space, type *Terminal*, open it, paste this and press Return:

  ```bash
  curl -fsSL "https://raw.githubusercontent.com/FmsJay/studiosync/main/installer/install_mac.sh?$(date +%s)" | bash
  ```
- **Linux:** in a terminal on the computer's own desktop:

  ```bash
  curl -fsSL "https://raw.githubusercontent.com/FmsJay/studiosync/main/installer/install_linux.sh?$(date +%s)" | bash
  ```

It always installs the newest released version. It asks for an invitation (paste it, type *s* to start a studio, or press Enter for
neither yet), your name, whether you want the plug-in pack and the extras, and which music app you're used to: pick one and it adds
[ReaPersona](https://github.com/FmsJay/ReaPersona) and sets REAPER up to feel like it. Then it installs what's missing from official
sources:

- **Apps:** REAPER, Syncthing, Tailscale, and Google Drive for desktop (Windows and Mac; Linux has no Drive app).
- **REAPER extensions:** ReaPack, js_ReaScriptAPI and SWS. ReaImGui is no longer needed.
- **StudioSync** through ReaPack, with its extension, and the **StudioSync Hop** plug-in (playing a bandmate's plug-ins), which ReaPack
  can't install.

It sets up the shared folder (in your home folder, named after the studio) and pairs it with your collaborator, then opens StudioSync's
window. At the end it lists only what's still left, such as your collaborator letting you in. Restart REAPER once afterwards: the extension
and the Hop plug-in load on REAPER's next start.

Already use REAPER with ReaPack? Add `https://github.com/FmsJay/studiosync/raw/main/index.xml` as a repository and install **StudioSync**;
run the install line once anyway for the Hop plug-in.

On a Mac, a downloaded `Install StudioSync (Mac).command` is blocked the first time: use the Terminal line above instead (nothing to
unblock), or open it, then System Settings > Privacy & Security > **Open Anyway**. A newly installed REAPER opens with its evaluation
reminder: wait for its countdown, then *Still evaluating* (REAPER's own licence: reaper.fm).

**Or let an AI do it.** In Claude Code, on the computer being set up, point it at `installer/SKILL.md` ("set up StudioSync using
installer/SKILL.md"). It explains each prompt before it appears, and asks before every download.

## Requirements

| | Windows | Mac | Linux |
|---|---|---|---|
| System | 64-bit | Apple Silicon or Intel | x86_64 or aarch64 (tested on Ubuntu 24.04) |
| StudioSync's window | Microsoft's WebView2 Runtime: Windows 11 has it; on Windows 10 install the free Evergreen runtime | built in (WebKit) | WebKitGTK 4.1 or 4.0 (`libwebkit2gtk-4.1-0` on Ubuntu and Debian, `webkit2gtk4.1` on Fedora) |
| Drawing on the tracks | js_ReaScriptAPI | js_ReaScriptAPI | js_ReaScriptAPI (x86_64 only) |
| Live audio and the direct link | Tailscale (or the studio's *Connect without Tailscale too*); a firewall rule Health offers to add | Tailscale | Tailscale (the installer asks before using sudo) |
| Cloud copy | Google Drive for desktop | Google Drive for desktop | none (rclone can stand in) |

Without WebView2 or WebKitGTK, StudioSync says why and offers its pages in your browser instead. Every computer needs REAPER 7.18 or newer.

## Start a new studio

For a band, or for one song with someone: it's the same thing, so name it what it is.

1. Run the installer and type *s* when it asks for an invitation, then give the studio a name. (Or press Enter, and later press
   **Start a studio** on StudioSync's **Studio** page.)
2. In REAPER, open your project. The Studio page offers **Share with *your studio***. A project that isn't ready yet (takes in one item,
   mixed sample rates, files from outside the project...) opens **Health > Prepare this project** first; after its Continue, Share goes on.
3. **Invite people** on the Studio page: **Invite a collaborator** makes a message to send each person, with install lines for someone new
   and a join code for someone who already has StudioSync. You can invite a guest too (how long they stay, which projects they see).
4. When they've run it, a note at the top of StudioSync's window says **Let *them* in**: press it.

Syncing needs no account: only your computers and the shared folder, and files move while both are online. The optional Google Drive copy
uses a Google account. Live audio and the direct link go over the studio's Tailscale network. REAPER keeps its own licence (reaper.fm).

## Collaborators: start here

An invitation line runs an installer, so only run one from someone you know, and check it downloads from
`raw.githubusercontent.com/FmsJay/studiosync/`. A join code (`studiosync-join:...`) is only data: it runs nothing.

1. Paste the line from the invitation (Windows: PowerShell; Mac: Terminal; Linux: a terminal). Already have StudioSync? Press
   **Paste a join code** on the Studio page and paste what they sent.
2. Tell them you've installed: their window shows **Let *you* in**. Once they press it, the studio's projects arrive in your shared folder.
3. On the Studio page, open a project. Its tracks arrive over the next moments.
4. Play and record as usual. What you change reaches everyone; anything that isn't yours to change is put back, with the reason.
5. To play together: **Session > Play together**. To undo anything: **History**.

Everything below is the detail.

## StudioSync's window

StudioSync has one window: a web view docked in REAPER. Open it from **Extensions > StudioSync**, **View > StudioSync**, the StudioSync
button on REAPER's toolbar (Settings > This computer > Window), or the action **StudioSync - Open page** (a menu of its pages at the mouse).
It opens by itself when a StudioSync project opens. The old **StudioSync - Panel** action is kept for keys and toolbar buttons bound to it:
it opens this window. The same pages work in a browser on this computer, and on a phone signed in to the studio's Tailscale (Settings >
Devices); what changes this computer's REAPER or the studio is refused from another device.

The pages:

- **Studio**: your studios (**Start a studio**, **Paste a join code**, **Invite people**), the studio's projects (who worked on each last,
  open one, share the project in front), who's online, what's waiting for you, new takes and mixes.
- **Session**: **Who's here** (each person's menu: Follow, hand over, make admin, remove from the studio; **Who can edit**, **Take
  control**, the claims), **Play together** (Follow, Real time mode, live audio) and **Rooms** (side rooms).
- **Project**: **Arrange** (the shared project drawn in the page, with its history on the same timeline), **Mixer** (the studio's tracks as
  channel strips, and your monitor mix of everyone's live audio), **Sheet** (lyrics and chords per section, edited live) and **Beat**.
- **Chat**: messages, to-dos and links for this room, this project or the studio; named channels and direct messages; files; notes pinned
  to a place in the project; **Draw in REAPER**; video calls and screen share between bandmates, peer to peer over Tailscale.
- **History**: **Changes** (undo one change, restore tracks or the whole project, open a moment in a side room), **Versions**, **Playback**
  (the project's life as a time lapse) and **Mixes** (render, stems, A/B, credits, studio templates, a copy outside the studio).
- **Plug-ins**: **This project** (who lacks which plug-in, stand-ins, drum maps), **Try a bandmate's**, **Find a plug-in** and **Plug-in pack**.
- **AI**: optional AI tools, shown when the studio turns them on; each run asks first.
- **Health**: **Checks** (what's in place for this project and computer, red first, with a fix button where there is one; **Set up
  everything I can**; **Prepare this project**), **Log**, **Updates**, Can't hear each other? and Send feedback.
- **Settings**: **You** (name, picture, colour, look), **This computer** (the window, sync, prints, track colours, cloud copy, Coming from
  another DAW?), **Studio** (owner and admins: live audio, connection, takes, phone alerts, the studio's call link, debug mode, updates
  from the studio's folder), **Devices** (talk mic, the phone link) and **Advanced**.

The top bar has Undo, Redo, **Sync and exit** (saves, waits until your changes have gone out, then closes the project or quits REAPER),
live audio's Mute and Deafen, and a bell for notes. Notes that need an answer (someone asking to be let in, to edit your claim, a
suggestion) show as a strip under it, with their buttons.

## How it works

```
<shared folder>/
  <Project>/
    session.json               tempo map, markers, sample rate, host
    rooms/<room>/
      events/   <person>-<time>.json    every change: a track, an item, a plug-in chain, a track's automation or its
                                        sends, as REAPER describes it
      media/    recordings and MIDI prints the items use (copied in once)
      claims/   <person>.json           the tracks and regions each person owns
      recall/   recall points (every handover, or saved by hand)
      status/   <person>.json           who's here, what they're doing
      chat/     messages, to-dos, links for the room (the project's and the studio's sit beside it)
      drawings/ what the room drew
      driver.json, mode.json            who drives; Claims / Open / Driver only / Admins only
      grants/<admin>.json               Admins only: who an admin let edit in this room
```

- **Share** (the host, **StudioSync - Publish session**) makes the project a studio project. The project must be prepared first; an
  untitled project is saved under the project's name, and a copy as it was before StudioSync is kept (History offers it back). A project
  name another collaborator already uses is refused.
- **Open** (a collaborator, **StudioSync - Open session**) opens the project straight into its main room, in a new tab; Live sync fills it.
- **Live sync** (everyone, always, whenever a StudioSync project is open) does the rest. See `docs/mirror-design.md`.
  - Every track and item has a permanent id (never its name), so unnamed and renamed tracks are fine.
  - What you change goes out a moment after you change it (after the drop, when dragging): items (position, fades, mute, lane, MIDI
    notes, copies, new items), tracks (name, lanes and which lanes play, folders, mute, fader, pan, width and pan mode, channel count, the
    FX button, the master/parent send, timebase, playback offset, group/VCA membership, lock, input FX and MIDI note names), sends between
    tracks (level, pan, mute, channels and their send envelopes), automation envelopes and their automation items (sent once you stop and
    leave them for 3 seconds), plug-in chains with their parameter automation (only while stopped: replacing a chain reloads the
    plug-ins), and the master track's plug-ins and automation (its fader and pan stay yours: that's your listening level).
    Which envelopes you show, which is armed and how tall their lanes are stay yours. Solo stays yours, and so does item grouping.
  - The project goes straight to the studio's other computers over the direct link (Tailscale), so a change lands in well under a
    second; Syncthing still carries every file, and its copy is the record. Without Tailscale it goes through Syncthing alone.
  - A collaborator's recording whose audio is still syncing shows as a grey item where it goes, until the file lands.
  - Files a plug-in loads by itself (sampler samples, impulse responses, amp models) are copied into the room. A collaborator gets each one
    at the same place when their computer has that folder; otherwise StudioSync says which plug-in wants which file and where the copy is.
  - Melodyne (and other ARA plug-ins) on a take: whoever edits it gets a print that travels as audio. They keep the editable take;
    everyone else plays the print. Freezing a track travels as its result; unfreezing brings it back.
  - The project's own settings travel with the tempo map and markers: title, author, project notes, track group names, the timebase, the
    ruler lanes and which lane each marker or region sits in.
  - What the studio changes comes in, the newest version of each object winning on every computer alike.
  - A change you may not make (someone's claim, say) is put back, with the reason. If it's someone's claim, they're asked (see Claims).
  - It never touches a track while you record on it.
- **MIDI** travels as notes. Whoever changes a MIDI part also renders a print (its sound, through their instrument), kept as the item's
  second take: "dry" is the notes, "wet" the print. Each person picks how parts play on their computer (Settings > This computer > Parts
  play): **Auto** (your instruments when every plug-in it plays through loads here, else the print), **Dry** or **Wet**. That choice never
  changes what anyone else hears.
- **Audio through a plug-in someone lacks** (an amp sim on a guitar, say) gets a wet take the same way, and the same choice picks which
  plays. While a track plays a wet take, its plug-ins are switched off on that computer only.
- **Prints render in the background**: a second, hidden REAPER renders each one from a copy of the project while you carry on, with a
  settings folder of its own (your plug-ins, none of REAPER's extensions, never your reaper.ini or Recent projects). On Windows it runs on a
  desktop of its own; on a Mac it uses a private copy of REAPER in `~/Library/Caches/StudioSync`. StudioSync adds a guard to the top of
  Scripts/__startup.lua so your own startup scripts don't run in it. A part is rendered once it has held still for 3 seconds.
- **Who prints**: whoever changed a part, when they have every plug-in it plays through; otherwise a collaborator in the project who does.
  **Print selected tracks here** (Settings > This computer > Prints) puts you in charge of those tracks.
- **Takes become lanes** (a studio setting): an item's takes are turned into fixed lanes by REAPER's own "explode takes to fixed lanes and
  add comp areas", so a comp you made by picking takes stays the comp.
- **Your colour, and who's working where**: everyone has a colour, the same on every computer. Settings > This computer > Track colours you
  see picks how tracks look on this computer only: the studio's colours, or who is working where.
- **Local mixing** (Session or Mixer): your faders and pan stay yours. Switching it off asks whether to take the studio's mix or send yours.
- **Nothing clips in a render**: prints and the final mix go through REAPER's render limiter at -0.3 dB.

## Live audio and playing together

Live audio is StudioSync's own: the extension sends your talk mic and your armed tracks (after their plug-ins) to the bandmates in the
project over the direct link, with Opus, and mixes what they send into your first output pair. It's never recorded. The studio's owner or
an admin turns it on or off (Settings > Studio > Live audio); it's on unless they turn it off. With a larger room, the project's hub can mix
everyone's live audio, one stream each way per person.

- **Mute me** and **Deafen** (top bar, kept per computer): Deafen also stops sending. **Hold to talk**: they hear you while it's held, even
  when you're muted. **Talkback** talks to one bandmate only. Each is also a REAPER action to put on a key.
- **Your talk mic** and what you send (kbit/s): Settings > Devices. Pick an input no track records from, and your talk stays separate.
- **The Mixer page** has your monitor mix: each bandmate's talk and play level, and mute, only for you.
- **Real time mode** (Session > Play together): whoever presses play, stop or record, everyone follows at the same spot. Its ways:
  - **Their time**: on the live audio; your backing is held back by the measured delay so what they play lines up with it, with a nudge
    for what the measurement can't see. For listening along.
  - **In time** (NINJAM style, recommended for playing along): everyone plays to their own copy; what someone records streams to you as
    it's written and plays one interval (N bars, Settings > This computer > Bars behind) behind, in time with the project. No server.
  - **Jam** is built into In time: everyone plays at once and hears the others one interval behind, each interval on its bar.
- **Follow** (Session > Play together): your playhead and view go with a person's, everyone's (whoever plays) or the driver's.
- **Bandmates' takes while they record** (Settings > This computer): as they come, in time (NINJAM style), or shown
  only (muted).
- **Video calls and screen share**: Chat, peer to peer over Tailscale with no outside server. The studio's own Discord, Zoom or Meet link
  (Settings > Studio > The studio's call link) gives everyone a button to it.
- **Browser guests** join one project and room with only a browser and an audio interface; their take is recorded on their side, lossless,
  and lands on "*name* (guest)" where the song was when they heard it.
- **Listening links** play the live session on a web page (a phone, a client), and the latest mix when nobody plays. Public links, beyond
  the studio's Tailscale, are the owner's choice (Settings > Studio > Public links).

The direct link and live audio are keyed with the studio's secret, which the owner's computer keeps; it changes when someone is removed.

## Actions

REAPER's Actions list keeps only what you'd put on a key: **Undo**, **Redo**, **Radial menu**, **Live sync**, **Draw**, **Open page**, and
live audio's **Mute me**, **Deafen**, **Hold to talk** and **Talkback**. Settings > Advanced > **Every StudioSync action in REAPER's
Actions list** shows the rest (Claim selected tracks, Local mixing, Keep selected tracks local, Take control, Final mix, Offload track FX,
Try a bandmate's plug-in, Run plug-in on a bandmate, Status, Update...). An action a key, a toolbar or a menu already uses always stays.

- **StudioSync - Undo** and **StudioSync - Redo**: bind them to Ctrl+Z and Ctrl+Shift+Z (Cmd on a Mac). In a StudioSync project they step
  back through your own changes only, for everyone, and ask first only when a collaborator changed the same thing since (REAPER's own undo
  would roll their changes back too). In any other project they're REAPER's normal Undo and Redo.
- **StudioSync - Radial menu**: REAPER's own menu at the mouse with Undo, Redo, Restore… (History), Take control, Real time mode, Chat and
  **Ping here** (a marker with your name on everyone's timeline for a short while). Each choice asks first just as its button does.
- **Claim selected tracks**, **Keep selected tracks local** (new tracks of your own that never go out: a reference mix, a guide; again with
  only those selected, it shares them) and **Local mixing** (on/off).

## Drawing on the tracks

Chat > **Draw in REAPER** (or the **StudioSync - Draw** action; needs js_ReaScriptAPI) draws over REAPER's arrange view for everyone in the
room, with a toolbar: Pen, Highlighter, Line, Arrow, Box, Circle, Text and Eraser, a colour and a size. Drawings sit on a bar and a track,
so they stay put however anyone scrolls or zooms. Done or Esc stops; clicks go to REAPER while you're not drawing. The web pages draw on
the same layer, over the Project and Mixer pages, and History shows each drawing from the moment it was drawn. You remove your own drawings;
admins can remove anyone's.

## Who may change what

- **Who can edit** (Session > Who's here; the studio's owner or an admin picks):
  - **Claims**, the default: anyone changes anything nobody else has claimed; what someone claimed only they change. A clash goes to whoever
    owns it, else whoever changed it more (`docs/clashes.md`).
  - **Open**: claims off, anyone changes anything.
  - **Driver only**: only the driver's changes reach everyone.
  - **Admins only**: the owner and admins, plus whoever an admin lets edit in that room.
- **Driver**: leads play and record for whoever follows. **Take control** makes you the driver; it checks everyone has caught up first,
  and every handover saves a version.
- **In Claims, what you edit becomes yours** while you work on it with a bandmate here, and lets go after 10 minutes without an edit, when
  you leave the room, or with Release. Claiming it yourself makes it lasting.
- **Editing what someone else claimed asks them**: your edit waits, and they get Release / Keep. Release: the claim moves to you and your
  edit goes to everyone. Keep, or no answer in 30 s: it's put back. Someone who isn't here can't be asked: their claim stands, and the
  driver or an admin can release it.
- **Suggestions**: an edit that reaches someone's claim goes out for what's yours, and what you did to theirs reaches them as Accept /
  Decline. Accepted, it lands as the owner's own change.
- **Working alone = full control**: while nobody else is in the room, everything you change goes out, whatever the claims.
- **Both changed something while apart**: whoever owns it wins; with no owner, whoever changed it more times since you split (a tie: the
  later one), on every computer alike. Yours stays in History.
- **Studio roles**: whoever started a studio is its **owner**, and can make people **admins**. Admins let people in, rename the studio and
  remove members; only the owner can remove an admin, hand the studio over or close it. This trusts the people in the studio: the list is a
  shared file, not a lock.
- **Removing someone** (their menu in Who's here): you get a minute to change your mind, then every computer in the studio stops syncing
  with theirs. Their claims go free, and what they made stays.

## History, rooms and mixes

- **History > Changes**: every change in the room, newest first, with filters. **Undo this change** (everything after it stays), restore
  selected tracks or the whole project to a moment, or **Open in side room** to check it's the right one first. Every restore goes to the
  others as new changes, so it can be undone the same way.
- **History > Versions**: saved versions (every handover, or **Save this version**), and the project as it was before StudioSync.
- **Old history is trimmed** once a day by the room's driver: changes older than 60 days that nothing needs go to `StudioSync history
  archive` beside the studio folder, not away for good.
- **Rooms** (Session > Rooms): a side room is a copy of the room you're in, in a new tab, to try things without changing the room. Send
  selected items to main, or bring everything the room changed into main (what main also changed since is listed as clashes; main keeps its
  own).
- **History > Mixes**: **Render current mix** puts the mix in the project's `mixes/` for everyone, and on Drive. **Export stems** renders
  one file per shared track into `stems/`. **Compare two mixes** plays two renders in turn at the same loudness (needs SWS). **Credits**
  writes `credits.txt` (who started which tracks, recorded which takes). **Save as studio template** keeps a project's tracks, routing,
  plug-ins, colours and tempo without its recordings; the Studio page then offers a new project from it. **Save a copy outside the
  studio** writes a plain REAPER project with every file it uses.
- **Stems in from anywhere**: drop an audio file into `<Project>/inbox/` in the shared folder, from any computer, and it lands in the project
  on a track named for it. "bar 17" in the file name starts it at bar 17, "@1:23" at 1 minute 23.

## Studios and projects

Each studio is its own shared folder: its own projects, collaborators, plug-in list, drum maps and Google Drive copy, and nobody in your
other studios sees it. `_band/band.json` in the folder says which studio it is. Project tabs keep their own studio, so two studios' projects
can be open at once.

- **Projects on this computer**: every computer gets every project's listing (a few KB), and a project in full only once it's opened
  there. **Keep every project on this computer** suits the computer that stays on. It works through Syncthing's ignore file (`.stignore`,
  never synced); StudioSync writes its own block there and leaves any other lines alone.
- **Guests** see only the projects they were given, for as long as the invitation says; then every computer stops syncing with theirs.
  That's hidden, not locked.
- **Updates**: through ReaPack (Health > Updates), or, with **Everyone runs StudioSync from the studio's folder** on (Settings > Studio),
  every computer runs `<studio>/_tools/studiosync`, and a new version put there reaches everyone.
- **The Google Drive copy** (Settings > This computer > Cloud copy): Syncthing moves files only while two computers are on at the same time.
  Live sync also keeps a copy of the room on Google Drive, so what someone does alone reaches the others even if you're never online
  together. Each person signs in with their **own** Google account; the host shares the `StudioSync - <studio name>` folder, and each
  collaborator adds it to their own My Drive with a shortcut, keeping its name.
- **Phone alerts** (Settings > Studio): a line in the free ntfy app when someone sends a message, records or renders a mix, through ntfy.sh
  or the studio's own ntfy server. The channel name is long and random; anyone who knew it could read the lines.
- **Debug mode** (Settings > Studio): every computer saves a report, a copy of its project, its log and errors into the studio's `_debug`
  folder at the end of each session.

## Plug-ins everyone has

Each computer sends the studio the names of the plug-ins it has (`<shared folder>/plugins/<you>.json`). What every collaborator has goes in
REAPER's FX browser as **StudioSync (everyone has)**, with a **StudioSync** category and one per kind (**StudioSync: EQ**, ...), shown after
REAPER restarts. Use those and the project sounds the same on every computer. Plug-ins > **Find a plug-in** searches the same list at once.

- **Stand-ins** (Plug-ins > This project): set something the studio has as a stand-in for a plug-in someone lacks; it's added right after
  the original on a computer missing it, and only there.
- **Try a bandmate's**: try a plug-in you don't have, live on the selected track, running on their computer (the Hop plug-in), and add it
  for real if you like.
- **Drum maps** (Plug-ins > This project, this computer only): say what a drum part was written for and what plays it here, and a small
  effect ahead of your instrument moves the notes. Maps are JSON files in `<shared folder>/drummaps`; General MIDI is built in.

**The studio plug-in pack** (the installers ask; free, each from its official release, nothing bundled): Surge XT, Dexed, OB-Xf,
CloudReverb, Airwindows Consolidated, Dragonfly Reverb, Chow Tape Model, BYOD, ZL Equalizer 2, ZL Compressor, ChowMatrix, and through ReaPack
the JSFX of Saike, Chokehold and chmaha's *DSP to JSFX*. **Extras** (about 1.3 GB): Neural Amp Modeler, AIDA-X, Odin 2, SnapTune, JC303,
RipplerX, Monique, and sforzando with the Salamander Grand piano and the MuldjordKit drums (on Linux: where Linux builds exist; no NAM or
sforzando). Plug-ins > **Plug-in pack** says what this computer lacks and gets it later.

## For your own scripts: the API

Toolbars, controllers and your own scripts can read who drives, who's here, who claimed what and whether Local mixing is on, follow what
happens, and ask StudioSync to take control, claim, keep tracks local, switch Local mixing or post to chat, each exactly as the window's
control does. It's all in REAPER's ExtState (section `StudioSync API`), so Lua, EEL and Python can use it. Fields, events, verbs and
examples: [docs/API.md](docs/API.md).

## Backups

Syncthing is a mirror, not a backup: a delete or an overwrite on one computer reaches every computer. Two layers fix that, best set up on
the host's always-on computer:

- **Syncthing versioning** on the studio's folder (*Edit folder > File Versioning > Staggered*, 30 days): keeps old copies of files that
  another computer changed or deleted, in the folder's hidden `.stversions`.
- **A nightly one-way copy to a cloud drive:** `tools/backup_to_drive.ps1` copies the shared folder and your local StudioSync projects into
  `G:\My Drive\StudioSync backup` (paths are parameters). It adds and updates files and never deletes from the backup. Never sync the same
  folder with both Syncthing and the cloud drive.

Closing REAPER without saving (or a crash) is safe. Next to each StudioSync project sits `<project>.bandsync-ids.json`, this computer's
record of which track and item is which: leave it where it is. When you reopen an older save, StudioSync recognises its tracks and items and
brings back what changed since. While Live sync runs, `<project>.bandsync-unsent.json` holds your changes that haven't gone out yet; after a
crash they're sent when the project opens again.

A backup or autosave of a shared project, opened by hand, isn't synced: StudioSync asks what it's for (a side room of its own, or just look).

## Limits

- Plug-in chains change only while the transport is stopped (replacing a chain reloads its plug-ins), and a plug-in a collaborator doesn't
  have stays in their copy as offline, its settings kept.
- Prints render through the item's track (not parent folders or sends) and only on a computer where all of that track's plug-ins load.
- Sends to and from a track that only exists on your computer stay yours; hardware outputs, record arm, inputs and monitoring stay yours too.
- Not synced, on purpose: render, metronome and recording settings, the master fader, item grouping, and Touch, Latch and Write automation
  modes (they go out as Read).
- The FX browser folder is written to `reaper-fxfolders.ini` while REAPER runs; REAPER may only show a changed folder after a restart.
- Time-selection claims are kept in seconds: inserting time before them doesn't move them.
- The shared folder trusts its members: an event says who made it, and nothing checks that beyond the folder's own sharing. Share it only
  with your studio.
- Live audio is a little late (the network): Their time lines it up for listening; In time is for playing along.
- Projects shared with StudioSync before 0.30 are left alone: share them again to sync them.

## Licence

StudioSync is free software under the GNU General Public License, version 3 or later (see `LICENSE`).
