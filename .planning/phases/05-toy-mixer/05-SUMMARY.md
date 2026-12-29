---
phase: 05-toy-mixer
plans: [01, 02, 03, 04, 05]
status: built
completed: 2026-12-28
---

# Phase 5: Toy mixer redesign, summary

## Built

- **05-01 Playful**: look setting, toy theme, channels, layouts for 0 to 7 rooms, several pictures, full screen, dress-up per camera.
- **05-02 Plain**: the same layouts, pictures and full screen as charts and faders. Replaces the old cards.
- **05-03 First run, room picker, sessions**: six steps with permissions and a sound check; existing users skip it.
- **05-04 Icon and splash per look** (Android), changed only while the app is in the background and idle.
- **05-05 Remaining screens**: settings, session details, logs, help, about, phones, scanner, update strip, sheets and dialogs.
- **05-06 First evening on a phone**: instant cards, steady bars, a picture key, zoom on the monitor, own order while listening, clearer picker and loading states.
- **05-07 Second evening**: frame keys, emoji stickers, copying settings from phone to phone (one QR code) or as a file, a minimum size for pictures.
- **Added on request**: what happens when headphones or the car disconnect (`OutputGuard`).

## Independent review

Two reviewers who wrote none of the code reported 20 findings. All were checked in the code and fixed. The worst: stored settings arriving during an automatic start restarted it halfway and left a room playing that Stop could not reach. Reproduced with the real player library, gone after the fix.

## Not checked: needs a real phone

1. Lock the screen with a picture on; the sound goes on.
2. Start, stop while connecting, start again; nothing sounds after Stop.
3. Car and headphones: connect, disconnect, pause, stop, with both settings.
4. Pinch, pan and faders by hand, now also on the monitor; holding a channel to move it; the time until the meter moves.
5. Icon and splash after changing the look, in both directions; the home screen shortcut after the update.
6. Taps on the notifications; the alert after Android ended the app.

7. Copy settings from phone to phone by QR code, and through a file; a custom emoji from the keyboard.

## Known and left

- The default colour of a room nobody has dressed up depends on its place among all cameras, so adding a camera can change it.
