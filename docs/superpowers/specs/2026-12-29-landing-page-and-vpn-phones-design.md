# Landing page, and phone to phone away from home

## Why

On holiday there is no home network: two phones on mobile data, joined by
Tailscale or another VPN, should work like two phones on one Wi-Fi. And getting
to tonight's setup, or to sharing the microphone, should take one tap instead of
a walk through Settings.

## What was found

Tested with the app's own host and pairing code on a real tailnet between two
network namespaces, each behind a carrier-style NAT:

- Works: pairing by typing the `100.x` address; the sound then plays.
- Fails: the QR code (it held one address, the mobile one), finding the phone by
  itself (a VPN carries no broadcast), and a phone paired at home (only the home
  address was remembered).
- The sound is fetched twice, to play it and for the meter: 334 MB an hour,
  2.7 GB in 8 hours. (1.9 GB of it is sound, the rest is packaging.)

## Approaches

1. Let people type addresses, and only write a guide. Nothing to build, but it
   fails at the moment of use, and pairing would be needed again on every trip.
2. Prefer the Tailscale address in the QR code. Cannot be told apart for certain:
   `100.64.0.0/10` is also what mobile carriers use. Worse than the LAN at home.
3. **Chosen:** a phone tells all its addresses, the other remembers them and
   takes the first that answers with the right id. Same code for every network.

## Decisions

Agreed: *Home cameras* is what opens by default; the overview is called
*landing page*; a start page opens ready but starts nothing; a session that was
running, listening or sharing, comes first.

Addresses
- `/pair` and `/status` (both need a code or token) carry `addresses`; the QR
  code carries them as `a`, next to the `h` older versions read.
- Sorted: Wi-Fi, VPN, mobile. Read again every 10 s while sharing.
- The code is sent only to an address that answered with the id of the QR code.
- The monitor keeps old addresses behind the newest ones, 8 at most.
- Only on mobile data without a VPN: the page says so instead of a QR code.

Data
- When either phone is on mobile data, the monitor asks for `format=ulaw` (half
  the size) and opens no meter; the level comes from the other phone.
  An older host ignores the parameter and sends what it always did.
- A room on the full format moves over when its phone changes to mobile data.

Rooms
- `RoomGroup.cameras` / `.phones` each remember the rooms they last listened to.
  A choice with a camera in it counts as cameras, so a mix of both stays a mix.
- Choosing a group never touches a running session.

Landing page
- First tab. Rooms by group, use as microphone, last night, and warnings only
  when something is wrong: low volume, not charging, permissions, mobile data.
- A running session or a microphone in use is shown there first.
- `AppSettings.startPage`: cameras (default), phones, microphone, landing page.

Out of reach here: real Android phones. To be tried by hand before a trip.

## What came of it

On the same tailnet, with the player of the app: the QR code pairs, 101 MB an
hour (0.8 GB in 8 hours), and after both phones lost their Wi-Fi the sound was
back through the VPN in 7.5 s. Two faults showed up on the way and are fixed:
the host hung up on a listener as soon as the send buffer was full instead of 5 s
later, and every phone took 6 s to open because mpv analysed a stream whose
header says it all.
