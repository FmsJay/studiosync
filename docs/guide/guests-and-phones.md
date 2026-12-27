# Guests and phones

Someone without REAPER can join from a browser. Your manager can listen in. And you can record an idea on your phone, on the bus.

**Does your guest have REAPER?** Then invite them as a studio guest: see [Studios and collaborators](studios-and-people.md#invite-collaborators).

## Record with someone who doesn't have REAPER

They need a browser, headphones and a microphone or audio interface. They hear the session, talk to you, and record onto a track of their own.

**You:**

1. Open **Session > Who's here** and find **Browser guests**.
2. Type their name and press **Make a guest link**. If they don't use Tailscale, the studio's owner can press **Make a public link** instead.
3. Send them the link. It works once.

**They:**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../images/guest.png">
  <img src="../images/guest-light.png" alt="The guest page on a phone: choices for input, channels and headphones, and the button Join with this interface" width="300">
</picture>

1. Open the link, best in Chrome or Edge, and put on headphones.
2. Choose their input and headphones, and press **Join with this interface**.
3. Press **Measure (loopback test)** once, so their takes land in time.
4. Press **Record a take**.

You'll find the takes on **Session > Takes**. **Listen or save** lets you hear one, and **Put in** adds it to the song. To end the visit, press **End** beside their name on **Who's here**.

On Windows, browsers can't use ASIO. If the guest's sound breaks up, have them close other music programs and set Windows to the song's sample rate.

## Let someone listen

A listening link plays your session live in a browser, or your latest mix when nobody is playing. Anyone with the link only listens. They hear what you all say as well as what you play, so mute yourself for anything private.

1. Open **Session > Who's here** and find **Listening links**.
2. Choose how long it works, from an hour to a week.
3. Press **Make a listening link** for someone on your Tailscale network, or **Make a public link** for anyone else.

**Stop link** ends it at once. Under **More** you set how many people can listen and how good it sounds.

**Public links** open part of your computer to the internet, so only the studio's owner can turn them on, and StudioSync warns first. They turn themselves off after 6 hours.

## Set up your phone

1. Install Tailscale on your phone and sign in to your studio's network.
2. On your computer, open **Settings > Devices > Open on your phone** and press **Show the phone link**.
3. Open the link on your phone. Treat it like a password.
4. Add the page to your home screen. On Android, press **Install the app**. On an iPhone, press **Share**, then **Add to Home Screen**.

Now you have the chat, the setlist, the lyrics and the song with you. Things that change your computer still have to be done at the computer.

## Record on your phone

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../images/phone.png">
  <img src="../images/phone-light.png" alt="The phone recorder: choices for track, name, what to play along to, count-in and input, above a large Record button" width="300">
</picture>

- **At home:** pick a track and press **Record**. You sing along to your computer, and the take goes into the song.
- **Anywhere else:** first press **Keep it on this phone**, which saves the latest mix. (Make a mix on **History > Mixes** if there isn't one.) Then record along to it, even without internet. The take goes in when your phone finds your computer again with that song open.

You can record sound, or MIDI with the keys and pads on the screen. Before you send a take you can listen, move it a little earlier or later, or record it again. Your phone keeps each take until your computer has it.

Wear wired headphones if you can. Bluetooth adds a delay that the phone can't measure.

Next: [Mixes and setlist](mixes-and-setlist.md)
