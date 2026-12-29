---
phase: quick-261229-gbk
plan: 01
subsystem: backup
tags: [google-drive, oauth, encryption, sessions, onboarding]
status: complete
completed: 2026-12-29
---

# Quick Task 261229-gbk: Google backup

## What the user will see

- Settings, "Google backup": connect, a password for the cameras, "Back up now".
  After that backups happen by themselves, never while listening.
- "Restore from Google" in the first setup and on that page: pick a device,
  enter the password, see what is in it, agree.
- Past sessions come back too, added to those on the device.
- Nothing of it in a build without a Google client.

## Decisions

- No URI handler. Google refuses custom schemes for desktop clients; the browser
  comes back to a port on 127.0.0.1.
- Only the cameras are behind the password, so that a lost password does not
  cost the rest. Addresses are taken out of the sessions for that reason: the
  player quotes whole stream URLs in its errors.
- One file per device. A new phone never overwrites the backup it is about to
  need.
- "Disconnect" forgets, it does not revoke: that would hit every device.
- Signing out is told by `signOutsProvider`. The sign-in calling the backup
  directly was a circular dependency that kept the account connected.

## Not verified

- Anything against the real Google: there is no client yet. Tests use a stand-in
  for the token page and Drive.
- That an Android and a desktop client of one project see the same folder.
- The consent sheet on a phone, and the sign-in on macOS and Windows.
