# Install StudioSync

One line sets up everything: REAPER if you don't have it, StudioSync, and the programs it needs. It takes about 15 minutes, and your computer asks for permission a few times.

**Someone invited you?** Use the line in their invitation instead. It joins their studio too. If you already have StudioSync, press **Join a studio** on **Studio > Home** and paste the invitation there.

## The line for your computer

**Windows:** press Start, type PowerShell, open it, paste this and press Enter:

```powershell
$f="$env:TEMP\studiosync_install.ps1"; iwr -UseBasicParsing "https://raw.githubusercontent.com/FmsJay/studiosync/v0.74.0/installer/install_windows.ps1" -OutFile $f; powershell -NoProfile -ExecutionPolicy Bypass -File $f
```

**macOS:** press Cmd+Space, type Terminal, open it, paste this and press Return:

```bash
curl -fsSL "https://raw.githubusercontent.com/FmsJay/studiosync/v0.74.0/installer/install_mac.sh?$(date +%s)" | bash
```

**Linux:** in a terminal on the computer itself:

```bash
curl -fsSL "https://raw.githubusercontent.com/FmsJay/studiosync/v0.74.0/installer/install_linux.sh?$(date +%s)" | bash
```

When it's done, **restart REAPER once**. Parts of StudioSync load only when REAPER starts.

## What it asks

1. **Invitation.** Paste one, type `s` to start your own studio, or press Enter to decide later.
2. **Your name,** as your bandmates will see it. Letters A to Z, digits, spaces, `-` and `_`.
3. **Free plug-ins.** A pack for the whole band, so everyone has the same sounds. You can also get it later: see [Plug-ins](plug-ins.md#the-free-plug-in-pack).
4. **Another DAW?** If you come from one, [ReaPersona](https://github.com/FmsJay/ReaPersona) can make REAPER's keys, mouse and look feel like it. You can change back at any time.

At the end it lists what's left for you, such as asking your bandmate to let you in.

## What it installs

Everything comes from its maker's own site:

- **REAPER,** with three free additions: ReaPack, SWS and js_ReaScriptAPI
- **Syncthing,** which keeps the band's files the same on every computer
- **Tailscale,** a private network between the band's computers
- **Google Drive** on Windows and macOS, for an extra copy in the cloud if you want one
- **StudioSync** and its plug-in **StudioSync Hop,** which lets you try a bandmate's plug-ins

You don't need Tailscale to share songs. You do need it to try a bandmate's plug-ins, for browser guests, listening links and invite links, and to use StudioSync on your phone.

## What your computer needs

| | Windows | macOS | Linux |
|---|---|---|---|
| System | 64-bit Windows 10 or 11 | macOS 12 or newer, Apple or Intel | 64-bit Intel, AMD or ARM |
| REAPER | 7.18 or newer | 7.18 or newer | 7.18 or newer |
| For the window | WebView2 (part of Windows 11, free for Windows 10) | nothing extra | WebKitGTK 4.1 or 4.0 |
| Cloud copy | Google Drive | Google Drive | not built in |

If the window can't open inside REAPER, StudioSync says why and opens in your browser.

Most of our testing is on Windows 11 with REAPER 7.86. On Linux we test Ubuntu 24.04. Bandmates' cursors and drawings over REAPER's tracks don't work on Linux computers with an ARM processor.

## If something gets in the way

- **macOS blocks the file you downloaded.** Use the Terminal line above. Or open **System Settings > Privacy & Security** and choose **Open Anyway**.
- **Nobody hears you on a Mac.** Turn REAPER on under **System Settings > Privacy & Security > Microphone**.
- **REAPER says it isn't free.** REAPER is a separate program with its own licence. Its reminder has a short countdown. After that, click **Still Evaluating** to go on.
- **The installer seems stuck.** The first time it starts, REAPER looks through all your plug-ins, which can take a while. Look for a question from REAPER behind other windows.

## If you already use ReaPack

1. In REAPER, open **Extensions > ReaPack > Import repositories**.
2. Paste `https://github.com/FmsJay/studiosync/raw/main/index.xml` and press OK.
3. Open **Extensions > ReaPack > Browse packages**, find **StudioSync**, install it and restart REAPER.
4. To try a bandmate's plug-ins, run the line for your computer once too. ReaPack can't install **StudioSync Hop**.

Next: [Studios and people](studios-and-people.md)
