# Studios and collaborators

A studio is your group's shared place: its projects, its collaborators, its chat. You can be in several, and have songs from different studios open at the same time.

## Start a studio

1. On **Studio > Home**, press **Start a studio** and name it.
2. Open a song in REAPER.
3. Press **Share with** your studio's name on **Studio > Home**.

If the song needs tidying first, StudioSync opens **Prepare this project**, for example when recordings sit outside the song's folder. Look through the list, press **Prepare the ticked ones**, and share. StudioSync keeps a copy of the song as it was: **History > Versions > More > Open it as it was before StudioSync**.

## Invite collaborators

1. On **Studio > Home**, press **Invite collaborators**.
2. Choose who it's for:
   - **A collaborator** is in the studio for good.
   - **A studio guest with REAPER** is in until a day you pick, with every song or only the ones you tick.
3. Press **Make the invitation** and send them the message.
4. When they've joined, a line at the top of StudioSync may ask about them. Press the button with their name to let them in. If you're playing or recording just then, they come in as soon as you stop.

Songs a guest can't see are hidden on their computer, not locked. Don't share anything with a guest that has to stay secret.

**They don't have REAPER?** Make a link for their browser instead: see [Guests and phones](guests-and-phones.md).

On the same page you can also:

- make an **invitation link** for someone already on your Tailscale network. It works once, within a day
- press **Revoke** beside an open invitation, so it lets nobody in
- give a guest more time with **Longer…**, choose their **Projects…**, or press **End now**

## Join a studio

- **You're new:** paste the line from the invitation into PowerShell (Windows) or Terminal (macOS and Linux).
- **You have StudioSync:** press **Join a studio** on **Studio > Home**, paste the invitation, and press **Join studio**.

Then tell whoever invited you, in case they have to let you in. The studio's songs appear on **Studio > Home**. Press **Open** to open one in REAPER.

The install line in an invitation runs a program on your computer. Only use one from someone you know, and check that it downloads from `raw.githubusercontent.com/FmsJay/studiosync/`. The line that starts with `studiosync-join:` only holds the studio's details. It runs nothing.

## Who may do what

| Role | Can do |
|---|---|
| **Owner** | Started the studio. Can do everything an admin can, and also make admins, turn on public links and end the studio |
| **Admin** | Lets people in, removes them, and changes the studio's settings |
| **Collaborator** | Works on songs and invites people |
| **Guest** | Works on the songs you chose, until the day you picked |

To change someone's role, open the menu beside their name on **Session > Who's here**. That's also where you find **Remove from the studio…**.

After you remove someone, you have a minute to press **Keep them**. Then every computer in the studio stops sharing with theirs. What they made stays in the studio, and the copies they already have stay with them.

## Your songs on Home

Each song is a card. **Open** opens it in REAPER, and the song you're in has **Arrange** instead. **Ask to join…** asks someone to come and work on it with you. **Copy link** gives you a link that opens the song for people in your studio.

In a card's **⋯** menu you can pin the song to the top, put it in a folder, say what stage it's at, open one of its rooms, or archive it.

**Disk space.** A song's recordings come to your computer when you open it. **Delete my local copy…** takes them off again, once another computer has everything. Nobody else loses anything. On a computer that's always on, you can turn on **Keep every project on this computer**.

**Studios.** The **⋯** menu on a studio's card has **Rename**, **Leave studio** and, for the owner, **End studio**. A studio you left moves to **Archived**.

## Two computers, one person

Do you use a desktop and a laptop? Open **Settings > Devices > Your computers** on both and press **Mine too**. The others then see you as one person.

## A copy in the cloud

Computers in a studio swap files while they're both on. If you're often on at different times, turn on **Settings > This computer > Cloud copy**. Your work then waits in Google Drive until your collaborators come online.

1. Everyone signs in to their own Google account.
2. The owner shares the folder **StudioSync -** *your studio* and lets the others edit it.
3. Everyone else adds a shortcut to that folder to their **My Drive**, and keeps its name.

How much is kept there is up to the owner and admins, under **Settings > Studio > Cloud storage**. It never takes anything off your computers.

## Alerts on your phone

The owner or an admin can turn on **Settings > Studio > Phone alerts (ntfy)**. You get a message through the free ntfy app when someone writes, records a take or makes a mix. Anyone who knows the channel's name can read those messages, so keep it in the studio.

Next: [The window](the-window.md)
