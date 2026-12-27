# Plug-ins

You don't all need the same plug-ins. StudioSync knows who has what, fills in for what's missing, and lets you play through a plug-in that only your collaborator has.

## If you don't have a plug-in

You still hear the part. A collaborator's computer that has the plug-in makes a recording of the sound, a **print**, and yours plays that. The plug-in and its settings stay in the song for everyone who has it.

**Plug-ins > This project** lists what you're missing and what you hear instead. From there you can:

- get it, if it's in the free pack
- press **Set a stand-in** to choose a plug-in the studio uses instead, and **Apply stand-ins here** to put it in on your computer only

Would you rather always hear the print, or always your own plug-ins? Choose under **Settings > This computer > Sync > Parts play (MIDI and audio)**.

## Use what everyone has

At the top of **Plug-ins > This project** you can search and add plug-ins to your selected track. Keep **Only what everyone has** ticked, and the song sounds the same everywhere. REAPER's own plug-in list also gets a folder called **StudioSync (everyone has)**. New plug-ins show there after REAPER restarts.

Working on both Mac and Windows? Pick VST3 or CLAP plug-ins. AU plug-ins only run on a Mac.

## Try a collaborator's plug-in

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../images/try-plugin.png">
  <img src="../images/try-plugin-light.png" alt="Plug-ins &gt; Try a collaborator's: Juno's Plate Reverb running live on the Lead Vox track, with sliders for its knobs, and two more plug-ins to try" width="100%">
</picture>

The plug-in runs on your collaborator's computer. Only sound, MIDI and settings travel between you. You both need Tailscale and **StudioSync Hop**, which the installer adds.

1. Select a track in REAPER.
2. Open **Plug-ins > Try a collaborator's**, find the plug-in and press **Try**.
3. Your collaborator gets a question and presses **Allow**.
4. Play, and turn its knobs on the page. **Show its window** asks to see the real thing.

Then press one of these:

- **Add to track** keeps it in the song. It goes on running on your collaborator's computer, and the others hear a print.
- **Print** records what it does to your time selection, on a new track.
- **Stop** ends it. Your collaborator can stop it at any time too.

## How prints are made

Three seconds after a part stops changing, a second copy of REAPER makes the print in the background. It doesn't touch the song you're working on or your settings. Normally the computer of whoever changed the part does it, if it has all the plug-ins. To give your own computer the job for certain tracks, select them and press **Settings > This computer > Prints > Print selected tracks here**.

## Drum maps

Was a drum part written for another drum plug-in than yours? Then the kick may play a cowbell.

1. Select the drum track in REAPER.
2. Open **Drum maps** on **Plug-ins > This project**.
3. Set **Written for** and **Played here on**.

This changes what you hear, not the notes. If your drum plug-in isn't listed, **Make a map…** saves one for the whole studio.

## The free plug-in pack

The installer offers it, and you can add it later on **Plug-ins > This project**. Each plug-in comes from its maker's own site.

- **Get the pack:** synths, reverbs, EQs, compressors, tape and more, such as Surge XT, Dexed, OB-Xf, Airwindows Consolidated and Dragonfly Reverb.
- **Get the extras:** bigger ones, about 1.3 GB, such as Neural Amp Modeler (not on Linux), Odin 2, a grand piano and a drum kit.

Next: [Guests and phones](guests-and-phones.md)
