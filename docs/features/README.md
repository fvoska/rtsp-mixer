# What Roomtone can do

Written by the `app-features` skill from `features.json`. Do not edit this page.

Checked against the code of version 2.7.0. ✓ means the code does it on that platform, – that it does not.

- **Android:** what Roomtone is made for and tested on.
- **Linux:** built and tested on Omarchy.
- **macOS:** builds are released, but nobody has tried every feature.
- **Windows:** builds are released, but nobody has tried every feature.

## Listening

| Feature | Android | Linux | macOS | Windows |
| :-- | :-: | :-: | :-: | :-: |
| **Several rooms at once**<br>Hear two or more rooms at the same time, each as loud as you like. | ✓ | ✓ | ✓ | ✓ |
| **Volume and mute per room**<br>Turn one room down or mute it while the others go on. Both are remembered. | ✓ | ✓ | ✓ | ✓ |
| **Add a room while listening**<br>Add or remove a room without interrupting the others. | ✓ | ✓ | ✓ | ✓ |
| **See how loud a room is**<br>Speakers, bars and words show how loud a room is right now, measured from its sound and compared with how quiet that room normally is. | ✓ | ✓ | ✓ | ✓ |
| **The last 60 seconds**<br>Bars show the last minute of every room, with everything above your trigger lit. | ✓ | ✓ | ✓ | ✓ |
| **Sensitivity**<br>One slider sets how far above its quiet level a room has to be to light up. | ✓ | ✓ | ✓ | ✓ |
| **Realtime or Buffered**<br>Choose the lowest delay, or a buffer of the depth you set for a flaky WiFi. | ✓ | ✓ | ✓ | ✓ |
| **Battery saver**<br>Turns the meters off and keeps pictures small. The sound goes on. | ✓ | ✓ | ✓ | ✓ |

## Through the night

| Feature | Android | Linux | macOS | Windows |
| :-- | :-: | :-: | :-: | :-: |
| **Goes on with the screen off**<br>Keeps listening while the screen is off or another app is open. | ✓ | ✓* | –* | –* |
| **Comes back by itself**<br>A room that drops is connected again, for as long as it takes. | ✓ | ✓ | ✓ | ✓ |
| **Notices dead connections**<br>A connection that is open but sends no sound is found and made again. | ✓ | ✓ | ✓ | ✓ |
| **Stays live**<br>After a stall it catches up, so you do not hear the past. | ✓ | ✓ | ✓ | ✓ |
| **Fetches only the sound**<br>Without a picture only the sound is sent, which suits weak WiFi and saves battery. | ✓ | ✓ | ✓ | ✓ |
| **Alert when a room stays away**<br>Notifies you when a room has been gone for 5 minutes. | ✓ | ✓ | –* | ✓ |
| **Alert when the app was ended**<br>A loud notification when Android ends the app while it listens. | ✓ | – | – | – |
| **Warns when the phone is turned down**<br>Says so when the media volume is below 20%, and brings up the slider with a tap. | ✓ | – | – | – |
| **Says what is wrong**<br>A room that is lost, silent, muted or turned down to 0 is named, never shown as fine. | ✓ | ✓ | ✓ | ✓ |
| **On the lock screen**<br>A notification and media controls say how the rooms are, with pause and stop. | ✓ | – | – | – |
| **When headphones or the car disconnect**<br>Choose whether the rooms play on from the phone or go quiet. Listening never stops because of it. | ✓ | – | – | – |
| **Goes on where it was**<br>If it was listening when it closed, it goes on as soon as it is opened again. | ✓ | ✓ | ✓ | ✓ |

- *Goes on with the screen off, Linux:* Keeps the computer from going to sleep while listening.
- *Goes on with the screen off, macOS:* Nothing keeps the computer awake.
- *Goes on with the screen off, Windows:* Nothing keeps the computer awake.
- *Alert when a room stays away, macOS:* Notifications are not set up for macOS.

## Pictures

| Feature | Android | Linux | macOS | Windows |
| :-- | :-: | :-: | :-: | :-: |
| **A picture when you want one**<br>Off by default, one tap per room to look, up to four on screen at once. | ✓ | ✓ | ✓ | ✓ |
| **Zoom that is remembered**<br>Pinch or double-tap to zoom and drag to move. Every camera opens on the same spot next time. | ✓ | ✓ | ✓ | ✓ |
| **Full screen with the other rooms**<br>The other rooms stay at the edge of the picture and say how they are. | ✓ | ✓ | ✓ | ✓ |
| **Picture quality by itself**<br>As sharp as the network allows, or a quality you choose per camera. The sound is never interrupted by it. | ✓ | ✓ | ✓ | ✓ |

## Where the sound comes from

| Feature | Android | Linux | macOS | Windows |
| :-- | :-: | :-: | :-: | :-: |
| **UniFi Protect**<br>Finds the cameras of your console with an API key. | ✓ | ✓ | ✓ | ✓ |
| **Any RTSP camera**<br>Reolink, Tapo or any other camera with an RTSP address. | ✓ | ✓ | ✓ | ✓ |
| **A spare phone as the microphone**<br>A phone left in the room shares its microphone, also with its screen off. | ✓ | partly* | –* | partly* |
| **Listen to a paired phone**<br>Pair once with a code. After that the phones find each other. | ✓ | partly* | partly* | partly* |
| **Battery of the other phone**<br>Shows how full the phone in the other room is, and warns when it runs low unplugged. | ✓ | ✓ | ✓ | ✓ |
| **Away from home**<br>Reaches the console, cameras and paired phones through your own VPN, such as Tailscale. At home it uses the local address. | ✓ | ✓ | ✓ | ✓ |

- *A spare phone as the microphone, Linux:* Works from the desktop, but is made for a phone.
- *A spare phone as the microphone, macOS:* The released app may not use the microphone.
- *A spare phone as the microphone, Windows:* Works from the desktop, but is made for a phone.
- *Listen to a paired phone, Linux:* By typing the code; there is no QR scanner.
- *Listen to a paired phone, macOS:* By typing the address and the code; the released app may not use the camera or wait for answers from the network.
- *Listen to a paired phone, Windows:* By typing the code; there is no QR scanner.

## Looks

| Feature | Android | Linux | macOS | Windows |
| :-- | :-: | :-: | :-: | :-: |
| **Playful**<br>The monitor is a toy mixing desk with a plastic channel for every room. | ✓ | ✓ | ✓ | ✓ |
| **Plain**<br>The same controls as charts and faders, with nothing that moves by itself. | ✓ | ✓ | ✓ | ✓ |
| **Dress up a room**<br>Any colour, eight speakers, eight faders and an emoji sticker for every room. | ✓ | ✓ | ✓ | ✓ |
| **Something in a muted speaker**<br>A sock, a teddy or a rubber duck goes into the speaker of a muted room. | ✓ | ✓ | ✓ | ✓ |
| **Your own pictures**<br>Use a picture as a sticker or for a muted speaker, cut out of its background if you like. | ✓ | partly* | partly* | partly* |
| **Themes and own colours**<br>Six themes, or your own background, main and second colour. | ✓ | ✓ | ✓ | ✓ |
| **Light, dark and OLED black**<br>In both looks, or as the system is set. | ✓ | ✓ | ✓ | ✓ |
| **App icon follows the look**<br>The icon and the start screen change with the look. Can be turned off. | ✓ | – | – | – |
| **Phone, tablet and desktop**<br>One room fills the screen, more share it, upright and sideways. | ✓ | ✓ | ✓ | ✓ |

- *Your own pictures, Linux:* Only plain backgrounds are found by themselves; the rest is rubbed out by hand.
- *Your own pictures, macOS:* Only plain backgrounds are found by themselves; the rest is rubbed out by hand.
- *Your own pictures, Windows:* Only plain backgrounds are found by themselves; the rest is rubbed out by hand.

## Every day

| Feature | Android | Linux | macOS | Windows |
| :-- | :-: | :-: | :-: | :-: |
| **Landing page**<br>One tap to the home cameras, the paired phones or this phone as the microphone, with a word when something could spoil the night. | ✓ | ✓ | ✓ | ✓ |
| **Opens where you want**<br>Choose what the app opens with. It never starts by itself. | ✓ | ✓ | ✓ | ✓ |
| **Rooms in your order**<br>Drag rooms into your order, or sort the list by name or use. | ✓ | ✓ | ✓ | ✓ |
| **Hide cameras**<br>Leave out cameras of the console that you never listen to. | ✓ | ✓ | ✓ | ✓ |
| **How the night went**<br>Every session with a timeline per room that shows when it dropped and for how long. | ✓ | ✓ | ✓ | ✓ |
| **A full log per session**<br>For the last 30 sessions, to read or save. Passwords and stream keys are taken out. | ✓ | ✓ | ✓ | ✓ |

## Setting up

| Feature | Android | Linux | macOS | Windows |
| :-- | :-: | :-: | :-: | :-: |
| **Guided setup**<br>A few steps from the first start to a sound check that lets you hear every room. | ✓ | ✓* | ✓* | ✓* |
| **Copy settings to another phone**<br>One QR code or a file hands the look, the rooms and, if you choose, the cameras to another phone. | ✓ | partly* | partly* | partly* |
| **Help in the app**<br>Guides for UniFi, Reolink, Tapo, paired phones and a VPN. | ✓ | ✓ | ✓ | ✓ |
| **Says when there is an update**<br>Offers the new version from GitHub in one tap. Afterwards it shows once what is new. | ✓ | ✓* | ✓* | ✓* |
| **Login kept safe**<br>API keys and camera passwords are kept in the secure storage of the system. | ✓ | ✓ | partly* | ✓ |
| **No cloud**<br>The sound goes from the camera to the app. Nothing is relayed. | ✓ | ✓ | ✓ | ✓ |
| **Widget in the Omarchy bar**<br>Status, volume and level of every room in the bar. | – | ✓ | – | – |

- *Guided setup, Linux:* Without the step for permissions.
- *Guided setup, macOS:* Without the step for permissions.
- *Guided setup, Windows:* Without the step for permissions.
- *Copy settings to another phone, Linux:* Hands them on both ways, takes them only from a file.
- *Copy settings to another phone, macOS:* Only with a file.
- *Copy settings to another phone, Windows:* Hands them on both ways, takes them only from a file.
- *Says when there is an update, Linux:* Opens the page of the release.
- *Says when there is an update, macOS:* Opens the page of the release.
- *Says when there is an update, Windows:* Opens the page of the release.
- *Login kept safe, macOS:* The released app is not signed, so it may keep the login only until it is closed.
