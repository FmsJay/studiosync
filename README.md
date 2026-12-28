<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/logo/studiosync-dark.svg"><img src="docs/logo/studiosync.svg" alt="StudioSync logo" width="96" height="96"></picture>
</p>

<h1 align="center"><img src="docs/logo/studiosync-wordmark.svg" alt="StudioSync" width="316" height="80"></h1>

<p align="center">by <strong>Whole Step</strong></p>

<p align="center">
  <strong>Collaborate in real time, right in your DAW.</strong><br>
  Record, edit and mix in the same REAPER project, wherever everyone is.<br>
  No StudioSync account, no central server. Free for everyone while in early access.<br>
  Free for two. Studios of three or more will need a one-time licence later.
</p>

<p align="center">
  <a href="CHANGELOG.md"><img src="https://img.shields.io/github/v/tag/FmsJay/studiosync?label=version" alt="Newest version"></a>
  <img src="https://img.shields.io/badge/REAPER-7.18%20or%20newer-orange" alt="For REAPER 7.18 or newer">
  <img src="https://img.shields.io/badge/for-Windows%20%7C%20macOS%20%7C%20Linux-lightgrey" alt="For Windows, macOS and Linux">
</p>

<p align="center">
  <a href="#install"><strong>Install</strong></a> &nbsp;·&nbsp;
  <a href="docs/guide/README.md"><strong>Guide</strong></a> &nbsp;·&nbsp;
  <a href="#help-and-ideas"><strong>Report a problem</strong></a>
</p>

<p align="center">
  <a href="https://ko-fi.com/fmsjay"><img src="https://img.shields.io/badge/Support%20on%20Ko--fi-ff5e5b?style=for-the-badge&logo=kofi&logoColor=white" alt="Support StudioSync on Ko-fi"></a><br>
  <strong>Early supporters:</strong> the first 100 people to donate $10 or more get a <strong>lifetime licence</strong> for their studio (planned price $49).<br>
  Any other amount <a href="#support-studiosync">comes off its price</a>.
</p>

<p align="center">
  <a href="https://youtu.be/Nb8e0-1iHUY"><strong>▶ Watch the trailer</strong></a> (1:30)<br><br>
  <a href="https://youtu.be/Nb8e0-1iHUY"><picture><source media="(prefers-reduced-motion: reduce)" srcset="docs/images/hero.png"><img src="docs/images/studiosync.webp" alt="StudioSync in REAPER, in short: four people edit one project at once, each cursor showing its person's picture. A clip one of them drags glides along on all four screens. Then someone shares a mix, and a collaborator's faders move to it" width="100%"></picture></a>
</p>

## Install

Download the installer for your computer. It sets up REAPER (if you don't have it), StudioSync and everything they need, in about 15 minutes. It asks its questions in a plain text window: type your answer and press Enter.

**Someone invited you?** Copy their whole invitation first, and paste it when the installer asks. You join their studio right away.

**Windows**
1. [**Download for Windows**](https://github.com/FmsJay/studiosync/releases/latest/download/StudioSync-Windows.zip) and open the zip.
2. Double-click **Install StudioSync (Windows)**.
3. If Windows says it protected your PC, choose **More info**, then **Run anyway**.

**Mac**
1. [**Download for Mac**](https://github.com/FmsJay/studiosync/releases/latest/download/StudioSync-Mac.zip) and open the zip.
2. Double-click **Install StudioSync (Mac)**. macOS stops it the first time.
3. Open **System Settings > Privacy & Security**, scroll down, choose **Open Anyway**, and open the file again.

**Linux:**

```bash
curl -fsSL "https://raw.githubusercontent.com/FmsJay/studiosync/v0.76.1/installer/install_linux.sh?$(date +%s)" | bash
```

Then restart REAPER once. StudioSync opens inside it, and **Studio > Home** has **Start a studio** and **Join a studio**.

<details>
<summary>Prefer to paste a command?</summary>

It runs the same installer, and your computer doesn't stop it.

**Windows:** press Start, type PowerShell, open it, and paste:

```powershell
$f="$env:TEMP\studiosync_install.ps1"; iwr -UseBasicParsing "https://raw.githubusercontent.com/FmsJay/studiosync/v0.76.1/installer/install_windows.ps1" -OutFile $f; powershell -NoProfile -ExecutionPolicy Bypass -File $f
```

**macOS:** press Cmd+Space, type Terminal, open it, and paste:

```bash
curl -fsSL "https://raw.githubusercontent.com/FmsJay/studiosync/v0.76.1/installer/install_mac.sh?$(date +%s)" | bash
```

</details>

<details>
<summary>Already use ReaPack? What gets installed? Which systems?</summary>

- **With ReaPack:** import `https://github.com/FmsJay/studiosync/raw/main/index.xml` and install **StudioSync**. To try a collaborator's plug-ins, run the installer once as well: it adds the **StudioSync Hop** plug-in.
- **What it installs:** REAPER, ReaPack, two REAPER extensions (SWS and js_ReaScriptAPI), Syncthing (keeps everyone's files the same), Tailscale (a private network for the studio), Google Drive on Windows and macOS (for an extra copy, if you want one), StudioSync and StudioSync Hop. It asks before it adds a pack of free plug-ins.
- **Systems:** 64-bit Windows 10 or 11, macOS 12 or newer, or Linux. Most of our testing is on Windows 11.

More in the [install page](docs/guide/install.md).

</details>

## Support StudioSync

StudioSync is an independent project. If it's useful to you, you can [**support it on Ko-fi**](https://ko-fi.com/fmsjay).

- **Every donation counts toward a licence.** Studios of three or more will need a one-time licence later, planned at $49. What you give now comes off its price.
- **First 100 supporters:** donate $10 or more and a lifetime licence is yours, for one studio and everyone in it.

Use an email address you'll keep. We'll write to you there once licences start.

## What you get

For songs, beats, podcasts, sound for film and games, or anything else you make in REAPER.

<img src="docs/images/hero.png" alt="REAPER with a song's tracks on the left, where four people work at once, each cursor showing its person's picture. StudioSync sits beside them on the right, open on the mixer" width="100%">

### One project on every computer

Tracks, takes, MIDI, plug-ins and faders stay the same for everyone, in the REAPER you already use. You see where each person is in the project, and you can leave a note, a voice note or a quick drawing right on the tracks.

<img src="docs/images/reaper-note.png" alt="Tracks in REAPER with a collaborator's sticky note that asks to hold a word longer, an arrow and a circle around the place on the lead vocal, and an outline around the part they have selected" width="620">

### Play and talk

Hear each other's playing and voices live, without another call app. Before a take, everyone sees who's ready and who still has to arm a track. Turn on **Keep what I play**, and one press saves the last few minutes, even if nobody was recording.

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/block-play-together.png"><img src="docs/images/block-play-together-light.png" alt="The Play together page: four people, all ready, above the Play, Record together and Stop buttons" width="620"></picture>

### Your mix, or everyone's

Turn the drums down in your headphones without touching anyone else's. On **My mix**, your faders, mutes and solos stay with you. Share your mix to let everyone try it, or switch to **Studio mix** and work on one mix together.

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/block-my-mix.png"><img src="docs/images/block-my-mix-light.png" alt="Two mixers for the same project: Mara has the vocal up and the drums down, Theo has the drums up and the vocal down, both on My mix" width="620"></picture>

### Hear it as it was

Watch your project grow from the first take to now. Stop anywhere, listen to how it sounded then, and compare it with now. Undo one change, or bring back a track or the whole project.

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/block-history.png"><img src="docs/images/block-history-light.png" alt="The Playback page: the song's tracks as coloured blocks, one colour for each person who worked on it" width="620"></picture>

### Try a collaborator's plug-in

Play through a synth, amp or effect you don't own, while it runs on your collaborator's computer. They say yes first. Press **Add to track** if you like it, and StudioSync prints its sound for everyone who doesn't have it.

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/block-try-plugin.png"><img src="docs/images/block-try-plugin-light.png" alt="The Try a collaborator's page: Juno's Plate Reverb running live on the Lead Vox track, with a slider for each of its knobs" width="620"></picture>

### Pick takes blind

The takes play as A, B and C, equally loud, with no names. Everyone picks a favourite, and then you see whose it was. One press puts the winner in the project for everyone.

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/block-takes-vote.png"><img src="docs/images/block-takes-vote-light.png" alt="The Takes page: a vote on three Lead Vox takes called A, B and C, and a closed vote that shows who recorded what" width="620"></picture>

### Guests, phones and the stage

Send a guest a link, and they record from their browser without REAPER. Catch an idea on your phone, even offline, and it goes into the project later. On stage, the setlist fills the screen and a foot pedal moves to the next song.

<img src="docs/images/stage-view.png" alt="Stage view: the song Harbour Lights in huge letters with its key and tempo, and large Back and Next buttons" width="620">

## Guide

- **Start here:** [your first project together](docs/guide/README.md#your-first-project-together), [install](docs/guide/install.md), [studios and collaborators](docs/guide/studios-and-people.md), [the window](docs/guide/the-window.md)
- **Work together:** [playing together](docs/guide/playing-together.md), [editing together](docs/guide/editing-together.md), [history and backups](docs/guide/history.md), [plug-ins](docs/guide/plug-ins.md)
- **Share it:** [guests and phones](docs/guide/guests-and-phones.md), [mixes and setlist](docs/guide/mixes-and-setlist.md)
- **Look it up:** [health and troubleshooting](docs/guide/health-and-troubleshooting.md), [privacy and security](docs/guide/privacy-and-security.md), [keys and actions](docs/guide/keys-and-actions.md), [tools](docs/guide/tools.md), [what's new](CHANGELOG.md)

## Good to know

- **Playing live together:** StudioSync checks each connection and picks the best way for each person by itself. Everything else, from edits to takes and mixes, is real time wherever you are.
- **Your work stays with you.** It lives on your own computers, and in your own cloud drive if you connect one. Everyone in a studio can open its files, so only invite people you trust.
- **Extra tools are there if you want them.** Split a mix into stems, or turn a recorded part into MIDI, right on your own computer. They're off until the studio's owner or an admin turns them on, and they ask before every run.

## Help and ideas

In StudioSync, press **Feedback** at the top of the window, then choose **Report a bug** or **Request a feature**. StudioSync takes out the names, folders and codes it knows, and you read the text before you send it.

You can also [open an issue here](https://github.com/FmsJay/studiosync/issues) or write to wholestepstudios@gmail.com. Found a security problem? Please email it instead of posting it: see [SECURITY.md](SECURITY.md).

## Licence and thanks

StudioSync is made by Whole Step. Its terms are in [LICENSE](LICENSE), and the notices for the work of others in it are in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md). REAPER is a separate program with [its own licence](https://www.reaper.fm/).

Thank you to the people behind REAPER, ReaPack, SWS, js_ReaScriptAPI, Syncthing, Tailscale, AOO, Opus, FLAC, libjuice, Monocypher and DPF.
