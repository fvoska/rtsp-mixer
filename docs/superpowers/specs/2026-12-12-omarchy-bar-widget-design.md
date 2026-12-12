# Omarchy bar widget for Roomtone — design

Mockup: https://claude.ai/artifact/F7xd2Y4Rvf2aWDFTUaHW99 (approved 2026-12-12).

**Intent.** On the Omarchy laptop, see at a glance that Roomtone is still
listening, and adjust each camera's volume, without bringing the app forward.

**Goals**
- Bar icon: Off (app not running / not monitoring), Listening (all live),
  Problem (any camera reconnecting/failed, bar urgent colour). Tooltip lists
  cameras.
- Click opens a card: per camera name + status, volume slider (right-click or
  speaker button mutes), horizontal level meter; "Open Roomtone" focuses or
  launches the app.
- Live data pulled from the running app.
- Plugin source committed in the repo (`linux/omarchy-plugin/fvoska.roomtone/`),
  installed by `install.sh` and shipped in the tarball.

**Non-goals.** Start/stop monitoring, selecting cameras, video, translations
beyond English, non-Omarchy desktops.

**Anti-goals.** Anything in the control path that can disturb a stream.

**Approaches**
1. *Unix socket, line-delimited JSON, widget polls* (picked): private to the
   user, two-way, native to Quickshell (`Socket`), nothing on disk.
2. Status file + command file: easy reads, clumsy writes, constant disk churn.
3. Localhost HTTP: TCP port reachable by other local users, needs a token.

**Protocol** (`$XDG_RUNTIME_DIR/roomtone/control.sock`, dir 0700). One JSON
object per line each way; one reply per request.
- `{"op":"status"}` → `{"ok":true,"monitoring":bool,"cameras":[{"id","name",
  "status":"live|connecting|reconnecting|failed|idle","volume":0-100,
  "muted":bool,"level":0-1}]}`
- `{"op":"setVolume","id":"…","volume":n}` (clamped 0–100) → `{"ok":true}`
- `{"op":"toggleMute","id":"…"}` → `{"ok":true}`
- Anything else / malformed / line > 4 KB → `{"ok":false,"error":"…"}`.

**App side.** Linux only, not under `flutter test`. Commands go through the
notifier's existing `setVolume`/`toggleMute`. Every failure logged and
swallowed. A live socket owned by another instance is left alone; a stale one
is replaced.

**Widget side.** QML bar widget built on Omarchy's `BarWidget`,
`WidgetButton`, `PopupCard`, `PanelSlider`. Polls every 250 ms with the card
open, 2 s closed, 5 s while the app is unreachable. Untrusted text shown as
PlainText.
