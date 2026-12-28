# Privacy and security

There's no StudioSync account and no StudioSync server. Your songs go straight from your computer to your collaborators' computers.

## Where your music is

- **On your studio's computers.** Everyone in the studio gets the songs they open.
- **In your cloud drive, if you want.** Only when you turn on **Settings > This computer > Cloud copy**, and in your own account.
- **Nowhere else.** We never see your songs, your chat or who's in your studio, unless you send us something yourself.

StudioSync does use the internet for its updates, for Tailscale and Syncthing, which connect your computers, and for things you turn on yourself, like phone alerts.

## Trust the people in your studio

Everyone in a studio can open the files in its shared folder. That includes messages to one person and songs that a guest can't see in the window. They're hidden, not locked.

So invite people you trust. If you remove someone, their computer stops getting anything new. They keep what they already have.

## What to keep to yourself

Don't post these anywhere, and don't put them in a bug report:

- an invitation, or the line in it that starts with `studiosync-join:`
- the phone link from **Settings > Devices**
- guest links and Tailscale's own invite links
- the name of your phone alerts channel

An invitation's install line runs a program on your computer. Only use one from someone you know, and check that it downloads from `raw.githubusercontent.com/FmsJay/studiosync/`.

## Connections

- **Tailscale** is a private network for your studio's computers. It's needed for collaborators' plug-ins, guests and phones, and it helps when a home or school network blocks things.
- **Without Tailscale:** an admin can turn on **Settings > Studio > Connection > Connect without Tailscale too**. Changes, live sound and calls then go straight between you without it.
- **Public links** let someone in from the open internet, to listen or as a guest. They're off until the owner turns them on. StudioSync warns first, and turns them off after 6 hours.

A phone or another browser can't change StudioSync's settings or your computer. That has to be done at the computer.

## Stem separation and other tools

The tools are off until the owner or an admin turns them on. **Split into stems** and **Audio to MIDI** run on your own computer and ask before every run. See [Tools](tools.md).

## When you report a bug

StudioSync takes out the names, folders, addresses and codes it knows, and shows you the text under **What's sent**. It can't know everything, so read it before you send it.

## Found a security problem?

Please don't post it. Write to wholestepstudios@gmail.com, and see [SECURITY.md](../../SECURITY.md) for what helps us.

Next: [Keys and actions](keys-and-actions.md)
