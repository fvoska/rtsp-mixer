# Hiding cameras of the console

## Why

A UniFi console lists every camera it has. Many of them, a driveway or a garage,
are never listened to and only make the list of rooms longer. Cameras added by
address and paired phones can be removed; those of the console could not.

## Approaches

- A. **Chosen:** one sheet with a switch per camera of the console, opened from
  a quiet line under the rooms and from Settings. Several cameras go at once,
  and the way back is where the way there was.
- B. A key on every row. Clutters the list it is meant to clear, and five
  cameras take five trips.
- C. Hiding what was not used for a while. A room could vanish without anybody
  having decided it.

## Decisions

- Only cameras of the console can be hidden; the others have their bin.
- A hidden camera is in none of the lists rooms are chosen from: "Which rooms?",
  the setup, and the sheet that adds a room while listening. It is not counted.
- Hiding switches the camera off, also in what a group remembers, so that
  nothing plays that cannot be seen. Showing it again leaves it off.
- A room of the running session cannot be hidden: its choice is what the app
  resumes with.
- The full list of cameras stays whole. Sessions, colours (which go by the place
  among all cameras) and the order are untouched.
- A new camera of the console is shown. With every camera hidden, the page says
  so and offers the sheet.
- Kept in `AppSettings` (`hiddenCameras`), so it travels with copied settings.
  Nothing changes on the console.
