# Editing together

Everyone works in their own REAPER, on the same song. When you're all online, a change usually reaches the others within a second.

## What stays the same for everyone

- tracks, folders, pan and track names
- recordings, items, fades, MIDI notes and automation
- plug-ins and their settings
- tempo, time signature, markers and regions

A take is sent while it's being recorded, without losing quality. You can play it before it's all there. Changing it has to wait until it is.

**My mix** keeps faders, manual mutes and solos private. On **Studio mix**, you share them with the others on that mix. A solo ends when its owner leaves. When you listen to someone's mix, you hear their changes live over the direct link.

The master fader, record arm, audio inputs and outputs, and REAPER's own preferences stay yours.

**If a computer crashes during a take,** StudioSync offers what was recorded when you open the song again.

## Who can edit

In a new room, anyone can change anything that nobody else is working on. When you edit a track, it's yours until you've left it alone for 10 minutes. StudioSync calls that a claim.

- **Keep a track for yourself:** select it in REAPER and press **Claim selected tracks**, under **Session > Play together > Who edits what > More**. It stays yours until you press **Release**.
- **Change something a collaborator has claimed:** just try. They get a question with **Release** and **Keep**. If they don't answer within 30 seconds, it goes back to how it was.

The owner and admins can choose another rule in the same place, under **Who can edit**:

| Rule | What it means |
|---|---|
| **Claims** | What nobody has claimed is free to change. This is how a room starts |
| **Open** | Anyone can change anything |
| **In control only** | Only the person in control can change things. The rest see **View only** |
| **Admins only** | Only the owner, admins, and people an admin lets in with **Let edit** |

**In control** means that you lead: people who follow you play and stop when you do. Press **Take control** on **Session > Play together**. StudioSync saves a version of the song first.

**Did two of you change the same thing while apart?** Both computers settle on the same result, and the other version stays in **History**.

## See each other in REAPER

Your collaborators' cursors, selections and mouse pointers show over REAPER's tracks, each in their own colour. A label says what they're doing. Click one to go there, or right-click it to follow them.

On macOS and Linux they show over the tracks only. On Windows you also see them on the track names and the mixer. You can turn each part off under **Settings > You > In REAPER**.

## The song in StudioSync

**Project > Arrange** shows the whole song, on any computer or phone.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../images/arrange.png">
  <img src="../images/arrange-light.png" alt="Project &gt; Arrange: drums, bass, Rhodes, guitar and vocals on a timeline with section names, two sticky notes and a collaborator's cursor" width="100%">
</picture>

It opens in **View**, where nothing you press changes the song. Press **Edit** to move, trim and draw for everyone. After 5 minutes without an edit it goes back to **View**.

## Notes and voice notes

- **Add note** pins a note at your cursor, for everyone. Drag it to move it, and press **Done** when it's dealt with.
- **Hold the microphone** beside **Add note** and speak to leave a voice note. Let go to send it. If someone is recording, it waits until they stop.
- **From REAPER:** run **StudioSync - Add a note here**.

## Draw on the tracks

- **Quick draw:** hold **Shift+Q** and move the mouse over REAPER's tracks. The others see your line at once, and it fades after a few seconds. You can change the key under **Settings > You**.
- **Drawings that stay:** press **Draw** on Arrange or the Mixer, or **Draw in REAPER** in Chat. They keep their place in the song.

## Chat

You can write to **This room**, **This project**, the whole studio, a channel, or one person. Type `@` and a name to get someone's attention, and use **+ File** for a sound, a picture or a PDF. Write `bar 33` in the song's chat, and it becomes a link that takes your cursor there.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../images/chat.png">
  <img src="../images/chat-light.png" alt="Chat: the studio talks about the drums and the tempo of the bridge, with conversations on the left" width="100%">
</picture>

A message to one person shows only for the two of you. It isn't locked, though: the files are in the studio's shared folder, where others in the studio could open them.

## Vote on takes

Do you want to pick a take without knowing whose it is?

1. Record a part more than once, with REAPER's **Fixed item lanes** turned on for that track.
2. Open **Session > Takes** and press **Vote blind** beside the track.
3. Everyone hears the takes as A, B and C, in their own order and equally loud. **Listen** plays one just for you. **Pick** your favourite.
4. When everyone has voted, or you press **End the vote**, you see who recorded what. **Use this take** puts it in the song for everyone.

You hear the takes as they were recorded, without the track's plug-ins.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../images/takes-vote.png">
  <img src="../images/takes-vote-light.png" alt="Session &gt; Takes: a vote on three Lead Vox takes called A, B and C, and a closed vote on Guitar that shows who recorded each take" width="100%">
</picture>

## Rooms: try something without touching the song

A room is a copy of the song in its own tab in REAPER. The recordings are shared, so it takes hardly any space.

1. On **Session > Rooms**, press **New room** and give it a name.
2. Press **Ask everyone here** if you want company. They get a question with **Open** and **Not now**.
3. Did it work out? Bring it back to the room it came from, called main here:
   - **Send selected to main** sends the items you've selected.
   - **Compare with main** lists what's different. Untick what you don't want, and press **Send the ticked changes to main**.
   - **Replace main with this…** makes main exactly like your room. Main as it was is kept in a room of its own.

**Archive** takes a room off the list. Nothing is deleted, and **Bring back** returns it.

## Good to know

- Plug-in changes arrive when you stop playing.
- **Drop a sound in from anywhere:** put a file in the song's `inbox` folder in the studio's shared folder, and StudioSync adds it on its own track. With `bar 17` in its name, it lands on that bar.
- **Keep a track to yourself:** run **StudioSync - Keep selected tracks local** on a new track. Run it again to share it.
- **On stage:** turn on **Settings > This computer > Sync > Live set: pause syncing while playing**, and nothing changes under your hands during a song.

Next: [History and backups](history.md)
