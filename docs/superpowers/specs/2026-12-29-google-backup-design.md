# Google backup

Settings and past sessions, kept in the person's own Google account, for the day
a phone is lost, broken or replaced. "Copy settings" cannot help then: it needs
the old phone or a file somebody saved.

## Decided with the owner

- Smoothest on Android; a browser is fine elsewhere.
- What is sensitive (addresses, API key, camera logins) is protected with a
  password.
- Past sessions are part of the backup.

## Approaches

1. **Hidden app folder in Google Drive** (`drive.appdata`), chosen. One place for
   every platform, a non-sensitive scope, out of sight and hard to share.
2. Android's own backup. Android only, and the app's storage is sealed with a key
   that stays on the old phone.
3. A visible file in Drive. Easy to share, move or delete by accident.

## What the person meets

- Settings, "Google backup": connect, back up now, last backup, the switch
  "Include your cameras", change the password, look at the backups, disconnect.
- Turning on "Include your cameras" asks for a password (8 characters or more,
  twice). Without a password the cameras stay out. It cannot be recovered.
- Backups happen by themselves: shortly after something changed and after a
  session. Never while listening. A failure is only shown on that page.
- One backup per device, so that a phone and a laptop never overwrite each other.
- Restore from that page or from the first setup: pick a backup, enter the
  password, see what is in it, agree. "Without the cameras" restores the rest
  when the password is lost.
- Disconnecting keeps the backups. Each can be deleted in the list.
- Builds without a Google client do not show any of it.

## The file

Gzipped JSON. Open: the settings, dresses, picture crops, past sessions.
Locked: `access` and `selected` of `SettingsBundle`, AES-256-GCM, the key made
from the password with Argon2id (19 MiB, 2 passes, 16 byte salt). The device
keeps the key, never the password, so that backups need nobody.

Event details of sessions can quote stream addresses: every address and login is
taken out before a session is written. Session logs (up to 18 MB) stay out, and
so do paired phones and volumes, as in "Copy settings".

A backup is input from outside: size limits also after unpacking, bounds on the
cost of the key, and the same `SettingsBundle.tryParse` as any other file.
Sessions are merged by id and never replace what is on the device.

## Signing in

- **Android:** `AuthorizationClient` of Play services. Its sheet the first time,
  silent afterwards. The app stores no token.
- **macOS, Windows, Linux:** the browser, OAuth with PKCE and a redirect to a
  port on 127.0.0.1 that is open only meanwhile. Google does not take custom URI
  schemes for desktop apps any more, so nothing is registered with the system.
  The refresh token goes to secure storage (the keyring on Linux).
- Disconnecting forgets the account on this device only. Withdrawing the
  permission at Google would hit every device and may delete the app folder.

## Has to be done by the owner

A Google Cloud project with one Android and one desktop client; see
`docs/google-backup-setup.md`. That both clients see one app folder is expected
but not verified.
