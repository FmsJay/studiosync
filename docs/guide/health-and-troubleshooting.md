# Health and troubleshooting

When something is wrong, open **Health** first. It says what it is in plain words, and often has a button to fix it.

## See what's wrong

**Health > Checks** lists what needs you at the top. Red has to be fixed, yellow is worth a look, green is fine. **Set up everything I can** starts what StudioSync can start by itself.

## You can't hear a collaborator

1. Press **Check my connection** on **Health > Checks**. It looks at your internet, each collaborator, live audio and Tailscale, and says what to do next. It changes nothing.
2. Still nothing? Check these:
   - Neither of you is muted, and neither has **Stop hearing others** on.
   - **On a Mac:** REAPER is on under **System Settings > Privacy & Security > Microphone**.
   - **On Windows:** if Health offers to let live audio through the firewall, press it.
   - **At work or school:** the network may block a direct connection. Tailscale usually gets through.
3. **Copy** gives you the result as text for your collaborator. There are no addresses or codes in it.

**The sound breaks up?** Use a cable instead of Wi-Fi. If Discord or Zoom is open too, mute it there and turn off its noise suppression.

## A song won't share, or looks messy

Press **Prepare this project…** on **Health > Checks**. It finds things like recordings outside the song's folder and unclear track names. Untick what you want to leave alone, then press **Prepare the ticked ones**. It saves a copy of the song first.

## Updates

On **Health > Updates**:

- **Update by itself** brings new versions when nothing is playing or recording.
- **Update StudioSync** gets the newest one now.
- **Go back to an older version…** opens ReaPack's list, where you pick one.

**Does StudioSync not start at all?** In REAPER, open **Extensions > ReaPack > Browse packages**, find StudioSync and install it again, or pick an older version.

## Report a bug or ask for a feature

Press **Feedback** at the top of the window, choose **Report a bug** or **Request a feature**, and write it in your own words.

- **What's sent** shows the exact text. StudioSync takes out the names, folders, addresses and codes it knows. Read it, and change your words if something private is left.
- Untick **Add versions and Health's checks** if you don't want those in it. They do help us.
- **Email it** opens an email to us. **Post it on GitHub** opens a page where everyone can read it, and you need a free account there.
- **Other ways** has **Copy**, a picture of the page with its texts blanked, and a file in your studio's folder.

Nothing is sent until you send that email or post that page yourself.

You can also write to wholestepstudios@gmail.com. Never send an invitation, a join code or your phone link.

## For the really stubborn ones

**Health > Log** shows what StudioSync has been doing. **Log files** opens a folder with a file for each day.

If we ask for more, **Settings > Advanced > Debug > Send a debug report** puts a report in your studio's own folder. It stays there until you send it to us.

Next: [Privacy and security](privacy-and-security.md)
