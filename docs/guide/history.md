# History and backups

StudioSync remembers every change to a song: who made it, when, and how to take it back. An undo is a change like any other, so you can undo that too.

## Undo one change

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../images/history-changes.png">
  <img src="../images/history-changes-light.png" alt="History &gt; Changes: a list of what Mara, Theo, Juno and Kit did, newest first, with an Undo button beside each change" width="100%">
</picture>

1. Open **History > Changes**.
2. Find the change. You can pick a person, a kind of change or a track, or search.
3. Press **Undo**. StudioSync shows what will happen and asks first. What was done after it stays.

Press a change to open it. **Go to it** shows you the spot in REAPER.

## Go back to an earlier moment

Open a change or a saved version, and choose:

- **Restore the whole project to here.** Only the person in control can do this.
- **Restore chosen tracks to here…**
- **Open in a new room…** to look or carry on from there, without changing anything for the others.

## Save a version

Going to try something big? Type a name on **History > Versions** and press **Save this version**. **Save a version…** in the **⋯** menu does the same from any page.

- Tick **Never clear out** to keep it for good. The song then goes to your cloud drive too, if you use one.
- **Saved automatically** has the versions StudioSync makes by itself, for example when someone else takes control.
- **More > Open it as it was before StudioSync** opens the song as it was when you first shared it.

If a collaborator had the track when you wrote automation, yours isn't lost. It waits at the bottom of the page, under **Your automation that wasn't shared**. Press **Put mine back** or **Discard**.

## Watch the song grow

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../images/history.png">
  <img src="../images/history-light.png" alt="History &gt; Playback: the song's tracks as coloured blocks, one colour for each person, with a slider for time and the Hear it as it was buttons" width="100%">
</picture>

**History > Playback** plays your song's life as a time lapse. Drag the slider to any day. Colour it **By person** or **By kind**, and scroll down for who did what, and when you were busiest. Watching changes nothing.

### Hear it as it was

1. Drag the slider to a moment.
2. Press **Listen to this point.** StudioSync makes a mix of the song as it was.
3. Press **Compare with now** to switch between then and now, at the same spot in the song.

Is the old one better? **Restore this point…** brings back the whole song or the tracks you choose. **Open this point in REAPER** opens it in a tab of its own, for you only.

## How long it's kept

After about 60 days, changes that no saved version needs move to a folder called `StudioSync history archive`, beside your studio's folder. They aren't deleted.

## Make a backup too

Your studio's folder is the same on every computer. So if someone deletes a file in it, it's gone everywhere. That's why a real backup matters:

1. **Keep deleted files for a while.** In Syncthing, open the studio's folder, choose **Edit > File Versioning**, then **Staggered File Versioning**, for 30 days.
2. **Copy the folder somewhere else every night,** to a disk or a cloud drive, with any backup program. Choose a way that only adds files and never deletes them. Don't let a cloud program sync the studio's folder itself.

## If REAPER crashes

Open the song again. StudioSync finds what hadn't been sent yet and sends it. If a take was cut off, it offers you what was recorded. If you closed the song with **Don't save**, it stays the way you left it: nothing you threw away comes back.

You may see small files beside your songs whose names end in `bandsync-ids.json` or `bandsync-unsent.json`. StudioSync needs them, so leave them there.

Next: [Plug-ins](plug-ins.md)
