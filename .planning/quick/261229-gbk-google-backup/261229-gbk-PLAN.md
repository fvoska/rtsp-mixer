---
phase: quick-261229-gbk
plan: 01
type: execute
wave: 1
depends_on: []
autonomous: true
spec: docs/superpowers/specs/2026-12-29-google-backup-design.md
must_haves:
  truths:
    - "No address, API key or camera login is readable in a backup, also not inside a session"
    - "A wrong password says so; without the password everything but the cameras can be restored"
    - "Nothing is uploaded while listening, and nothing in here can reach a stream"
    - "Restored sessions are added to those on the device, never instead of them"
    - "A build without a Google client looks as before"
---

<objective>
Settings and past sessions, backed up to the person's Google account and
restored on another device. Android natively, desktops through the browser.
</objective>

<tasks>
Test first, in this order (`lib/features/backup/`):

1. `services/backup_lock.dart`: `BackupKey.fromPassword`, `seal`, `open`.
   Tests: round trip, wrong password, tampering, absurd cost refused.
2. `models/settings_backup.dart`: `SettingsBackup.write` / `tryParse` / `unlock`,
   `withoutAddresses` for sessions. Tests: no secret in the unpacked bytes,
   garbage, a gzip bomb, an unknown version.
3. `services/drive_backups.dart`: list, save (update own, else create),
   download with a limit, delete. Tests against a local HTTP server.
4. `services/google_access.dart` + `google_browser_access.dart`: PKCE, state,
   cancelled, refused, scope not granted, refresh, `invalid_grant`.
5. `GoogleAccess.kt` and its channel; `RoomtoneActivity` passes results on.
6. `providers/google_backup_provider.dart`: connect, automatic backups (settle
   time, not while listening, skip when nothing changed, retry), password.
   `SessionHistoryNotifier.adoptPast`.
7. Screens, password dialog, routes, links in Settings and setup;
   `pages_test.dart` sweeps the new pages.
8. `--dart-define`s in the workflows, macOS entitlement for the local port,
   Linux keyring key, log patterns, setup guide, README, CLAUDE.md.

Verify: `flutter analyze --fatal-infos`, `flutter test`, an APK and a Linux build.
</tasks>
