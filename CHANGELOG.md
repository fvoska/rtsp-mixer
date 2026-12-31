# Changelog

## [2.8.0](https://github.com/fvoska/rtsp-mixer/compare/v2.7.0...v2.8.0) (2026-12-31)


### Features

* **updates:** show what is new after an update and check for updates while the app is open ([#90](https://github.com/fvoska/rtsp-mixer/issues/90)) ([d4e8803](https://github.com/fvoska/rtsp-mixer/commit/d4e8803e9d7f50e8827e6a6188a92866b4eb2901))

## [2.7.0](https://github.com/fvoska/rtsp-mixer/compare/v2.6.0...v2.7.0) (2026-12-30)


### Features

* **look:** keep the last picture sticker to come back to ([#86](https://github.com/fvoska/rtsp-mixer/issues/86)) ([d3c8ca5](https://github.com/fvoska/rtsp-mixer/commit/d3c8ca5ff5cc072731d2bf83d4ad05de53e5a1f5))
* **monitoring:** keep pictures on for 30 seconds after leaving the app ([#88](https://github.com/fvoska/rtsp-mixer/issues/88)) ([0b15d8c](https://github.com/fvoska/rtsp-mixer/commit/0b15d8c2d9cea27b4cbd98f109fb8c76157f7e6d))


### Chores

* **skills:** add skills for the feature list and Android store pictures ([#87](https://github.com/fvoska/rtsp-mixer/issues/87)) ([65049b9](https://github.com/fvoska/rtsp-mixer/commit/65049b9daf34e4951e9df53841f494930fe53b7a))

## [2.6.0](https://github.com/fvoska/rtsp-mixer/compare/v2.5.0...v2.6.0) (2026-12-30)


### Features

* **settings:** move the logs from the tab bar into the settings ([#84](https://github.com/fvoska/rtsp-mixer/issues/84)) ([95f091b](https://github.com/fvoska/rtsp-mixer/commit/95f091b8740091addbcc6a88f64b015ec4e0085d))

## [2.5.0](https://github.com/fvoska/rtsp-mixer/compare/v2.4.0...v2.5.0) (2026-12-29)


### Features

* **settings:** add colour themes and split settings into cards ([#82](https://github.com/fvoska/rtsp-mixer/issues/82)) ([7d569bd](https://github.com/fvoska/rtsp-mixer/commit/7d569bd2a2c358b60a4d3fceb078d98c72e81134))

## [2.4.0](https://github.com/fvoska/rtsp-mixer/compare/v2.3.0...v2.4.0) (2026-12-29)


### Features

* **cameras:** hide UniFi cameras you never listen to ([#80](https://github.com/fvoska/rtsp-mixer/issues/80)) ([4ce8504](https://github.com/fvoska/rtsp-mixer/commit/4ce8504338497c83f3e1c50ba2c498bbe7abd166))

## [2.3.0](https://github.com/fvoska/rtsp-mixer/compare/v2.2.1...v2.3.0) (2026-12-29)


### Features

* **landing:** show how loud each room is on the running session ([#78](https://github.com/fvoska/rtsp-mixer/issues/78)) ([378cada](https://github.com/fvoska/rtsp-mixer/commit/378cada611421e0f6338f7a6d0abf6f1c6997aed))

## [2.2.1](https://github.com/fvoska/rtsp-mixer/compare/v2.2.0...v2.2.1) (2026-12-29)


### Bug Fixes

* **landing:** greet by the time of day instead of always asking about tonight ([#76](https://github.com/fvoska/rtsp-mixer/issues/76)) ([a08bdd5](https://github.com/fvoska/rtsp-mixer/commit/a08bdd53d15b812b5146050537d36101870dd9ec))

## [2.2.0](https://github.com/fvoska/rtsp-mixer/compare/v2.1.0...v2.2.0) (2026-12-29)


### Features

* add a landing page and phone to phone listening through a VPN ([#75](https://github.com/fvoska/rtsp-mixer/issues/75)) ([dce09d0](https://github.com/fvoska/rtsp-mixer/commit/dce09d096790b053e0829fc7d7681dd45ec64255))
* **settings:** let the activity trigger go up to 95% ([#73](https://github.com/fvoska/rtsp-mixer/issues/73)) ([8f07272](https://github.com/fvoska/rtsp-mixer/commit/8f07272f4b0fea18749e903d6ebd65ee71a6299c))

## [2.1.0](https://github.com/fvoska/rtsp-mixer/compare/v2.0.0...v2.1.0) (2026-12-29)


### Features

* **look:** play sample sound in the dress-up preview and let its cable be unplugged ([#69](https://github.com/fvoska/rtsp-mixer/issues/69)) ([a02664a](https://github.com/fvoska/rtsp-mixer/commit/a02664a6544cefe522d6a210f45912e1e360f624))
* **monitoring:** automatic, remembered picture quality and a level meter that survives reconnects ([#67](https://github.com/fvoska/rtsp-mixer/issues/67)) ([ec9eb93](https://github.com/fvoska/rtsp-mixer/commit/ec9eb93c65471d40e38da3dc801a5da0d4f78c9b))
* **monitoring:** keep the other rooms on the full-screen picture and go to them with a tap ([#71](https://github.com/fvoska/rtsp-mixer/issues/71)) ([947d090](https://github.com/fvoska/rtsp-mixer/commit/947d090dbebf44b0102972bad774dbb78b275a6e))


### Bug Fixes

* **look:** keep the update strip in line on narrow phones ([#68](https://github.com/fvoska/rtsp-mixer/issues/68)) ([b4ba7cd](https://github.com/fvoska/rtsp-mixer/commit/b4ba7cd89c029ec8e760e92449d647fef0553fd6))


### Chores

* remove GSD and stop downloading Flutter in every cloud session ([#72](https://github.com/fvoska/rtsp-mixer/issues/72)) ([ea60cbf](https://github.com/fvoska/rtsp-mixer/commit/ea60cbfb917414a85ff882a19d44189ff45f2666))

## [2.0.0](https://github.com/fvoska/rtsp-mixer/compare/v1.16.1...v2.0.0) (2026-12-29)


### ⚠ BREAKING CHANGES

* **look:** the app looks and is laid out differently. After updating it asks once which look you want; cameras, settings and sessions are kept.

### Features

* **cameras:** sort the camera list, and explain when RTSP is off for a camera ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **linux:** Linux desktop build for Omarchy with a bar widget ([#64](https://github.com/fvoska/rtsp-mixer/issues/64)) ([fdba1b2](https://github.com/fvoska/rtsp-mixer/commit/fdba1b267db87b6e44dffc5acd9bed48fc5eddab))
* **look:** a new design in two looks, Playful and Plain ([#66](https://github.com/fvoska/rtsp-mixer/issues/66)) ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **look:** dress up every room with colours, speakers, faders, covers and stickers from emojis or your own pictures ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** choose whether to keep playing or go quiet when headphones or the car disconnect ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** layouts for any number of rooms on phone and tablet, in portrait and landscape ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** put rooms in your own order by holding and dragging them ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** say so and sound an alert when Android ends the app ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** show several camera pictures at once, with zoom and pan on the monitor that is remembered per camera ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** warn when the media volume of the phone is below 20% while listening ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **onboarding:** guided first run that ends with a sound check ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **sessions:** keep a full log of every session, to read and to save to a file ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **sessions:** show past sessions with a timeline per room and a log in plain words ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **settings:** copy settings to another phone by QR code or file ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))


### Bug Fixes

* **cameras:** changing the quality no longer writes its result to the wrong room ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **cameras:** passwords in camera addresses are no longer shown in lists ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** a camera that cannot be reached no longer restarts the first room over and over ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** a car that presses play as it connects no longer mutes the rooms ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** a silent, muted or turned-down room is no longer reported as listening ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** no room keeps playing after Stop, also when stopped while connecting ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** reconnect the moment the network is back after an outage ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** show added rooms at once, and keep the notification in step with them ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** the bars of the last minute no longer change height as they move ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** the sound meter starts in about 2 seconds instead of 12 ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))
* **monitoring:** weak WiFi no longer causes reconnects all night: stalls are skipped, and only the sound is fetched ([ab34b0e](https://github.com/fvoska/rtsp-mixer/commit/ab34b0e770e7be0445008cdf1e9c60725fa33614))

## [1.16.1](https://github.com/fvoska/rtsp-mixer/compare/v1.16.0...v1.16.1) (2026-09-27)


### Bug Fixes

* **monitoring:** run the PCM level tap on Windows via a named pipe ([#62](https://github.com/fvoska/rtsp-mixer/issues/62)) ([95457fb](https://github.com/fvoska/rtsp-mixer/commit/95457fb19de787612b6f7baa67e3e9d7195e8ae4))

## [1.16.0](https://github.com/fvoska/rtsp-mixer/compare/v1.15.0...v1.16.0) (2026-09-20)


### Features

* **updates:** check GitHub releases for updates and show a download banner ([#60](https://github.com/fvoska/rtsp-mixer/issues/60)) ([2579830](https://github.com/fvoska/rtsp-mixer/commit/257983074a651d4e731b21a768ff4cc23a986167))

## [1.15.0](https://github.com/fvoska/rtsp-mixer/compare/v1.14.0...v1.15.0) (2026-09-20)


### Features

* **peer:** show the host phone's battery level on the monitor ([#58](https://github.com/fvoska/rtsp-mixer/issues/58)) ([71f0f58](https://github.com/fvoska/rtsp-mixer/commit/71f0f5898ec461b3de5524364958a98ace264289))

## [1.14.0](https://github.com/fvoska/rtsp-mixer/compare/v1.13.1...v1.14.0) (2026-09-19)


### Features

* **monitoring:** catch up to the live edge with a speed nudge and add Realtime/Buffered stream modes ([#57](https://github.com/fvoska/rtsp-mixer/issues/57)) ([1245006](https://github.com/fvoska/rtsp-mixer/commit/12450065504b00c0697870e6af95c04f00ba66dd))
* **settings:** add battery saver mode toggle ([#49](https://github.com/fvoska/rtsp-mixer/issues/49)) ([b6e4008](https://github.com/fvoska/rtsp-mixer/commit/b6e40084ae11b42427e4b72b4db2d8f4e6e11cdc))

## [1.13.1](https://github.com/fvoska/rtsp-mixer/compare/v1.13.0...v1.13.1) (2026-09-19)


### Bug Fixes

* **build:** bump the Gradle wrapper to 8.14.3 so the release APK builds on Flutter 3.47 ([#53](https://github.com/fvoska/rtsp-mixer/issues/53)) ([f347814](https://github.com/fvoska/rtsp-mixer/commit/f3478141b535a79529763ea9ac60147b4ceb6b71))
* **build:** replace the removed kotlinOptions DSL, upgrade all dependencies, pin Flutter 3.47.5 ([#55](https://github.com/fvoska/rtsp-mixer/issues/55)) ([3350025](https://github.com/fvoska/rtsp-mixer/commit/3350025895b34030a6265438319fd96dc34de966))

## [1.13.0](https://github.com/fvoska/rtsp-mixer/compare/v1.12.1...v1.13.0) (2026-09-19)


### Features

* **monitoring:** real loudness meter from a PCM tap, level-driven card glow and 60 s waveform ([#50](https://github.com/fvoska/rtsp-mixer/issues/50)) ([8af2016](https://github.com/fvoska/rtsp-mixer/commit/8af2016db3eaffab3157a72b5037da2f2849e29c))
* **peer:** use a spare phone as a camera — host mode, LAN discovery, code/QR pairing ([#52](https://github.com/fvoska/rtsp-mixer/issues/52)) ([c9eb5d7](https://github.com/fvoska/rtsp-mixer/commit/c9eb5d793d76e4c12af8285f5aa5991854733c64))

## [1.12.1](https://github.com/fvoska/rtsp-mixer/compare/v1.12.0...v1.12.1) (2026-07-26)


### Bug Fixes

* **about:** link releases instead of diffs, make contact email a mailto link ([#47](https://github.com/fvoska/rtsp-mixer/issues/47)) ([498bf42](https://github.com/fvoska/rtsp-mixer/commit/498bf42c8a5cb511849f15448d567a921e3d45f5))

## [1.12.0](https://github.com/fvoska/rtsp-mixer/compare/v1.11.0...v1.12.0) (2026-07-25)


### Features

* **theme:** add an OLED black mode to the dark theme ([#44](https://github.com/fvoska/rtsp-mixer/issues/44)) ([b69f645](https://github.com/fvoska/rtsp-mixer/commit/b69f6450a0c575621ac738a98079176bb6866b21))


### Bug Fixes

* **monitoring:** make every session status surface tell the truth about stream health ([#46](https://github.com/fvoska/rtsp-mixer/issues/46)) ([78554fc](https://github.com/fvoska/rtsp-mixer/commit/78554fccc808f5f3b85cfa5b103059536d211716))

## [1.11.0](https://github.com/fvoska/rtsp-mixer/compare/v1.10.1...v1.11.0) (2026-07-25)


### Features

* **ui:** rebrand as Roomtone with light/dark theming, vendored typography, and a new logo ([#42](https://github.com/fvoska/rtsp-mixer/issues/42)) ([f019a4c](https://github.com/fvoska/rtsp-mixer/commit/f019a4c2b662ba319c6f0d8585d0557ce0a77dcc))

## [1.10.1](https://github.com/fvoska/rtsp-mixer/compare/v1.10.0...v1.10.1) (2026-07-25)


### Bug Fixes

* **about:** make in-app changelog hyperlinks tappable ([#40](https://github.com/fvoska/rtsp-mixer/issues/40)) ([50fdb77](https://github.com/fvoska/rtsp-mixer/commit/50fdb7736477474d60b5b031ae7487919797865b))

## [1.10.0](https://github.com/fvoska/rtsp-mixer/compare/v1.9.2...v1.10.0) (2026-07-24)


### Features

* **about:** render changelog as collapsible markdown releases ([#37](https://github.com/fvoska/rtsp-mixer/issues/37)) ([eab2ab2](https://github.com/fvoska/rtsp-mixer/commit/eab2ab26157d6a191a50737a7e09c08ffe3d6107))

## [1.9.2](https://github.com/fvoska/rtsp-mixer/compare/v1.9.1...v1.9.2) (2026-07-24)


### Documentation

* **readme:** rewrite README as a selling-point overview of app features ([#35](https://github.com/fvoska/rtsp-mixer/issues/35)) ([12fb9ed](https://github.com/fvoska/rtsp-mixer/commit/12fb9ed980b9cceb38d1bda25843f2534f0558d9))

## [1.9.1](https://github.com/fvoska/rtsp-mixer/compare/v1.9.0...v1.9.1) (2026-07-24)


### Documentation

* **readme:** add build status and latest release badges ([#33](https://github.com/fvoska/rtsp-mixer/issues/33)) ([22a4b74](https://github.com/fvoska/rtsp-mixer/commit/22a4b740c6549012493f12e3b65154c51ecff318))

## [1.9.0](https://github.com/fvoska/rtsp-mixer/compare/v1.8.0...v1.9.0) (2026-07-24)


### Features

* **about:** add About page with version, changelog, licenses, and contact info ([#31](https://github.com/fvoska/rtsp-mixer/issues/31)) ([b51df78](https://github.com/fvoska/rtsp-mixer/commit/b51df78b5182f5874ec266e3c09f90eed617cfbc))

## [1.8.0](https://github.com/fvoska/rtsp-mixer/compare/v1.7.0...v1.8.0) (2026-07-23)


### Features

* **monitoring:** absolute SPL level bar, variation-driven card highlight, and 10s waveform chart ([#29](https://github.com/fvoska/rtsp-mixer/issues/29)) ([e6b980a](https://github.com/fvoska/rtsp-mixer/commit/e6b980aeb61b0187e747fd36b96fd85178d48905))


### Bug Fixes

* **monitoring:** require positive liveness evidence before declaring a stream candidate alive ([#28](https://github.com/fvoska/rtsp-mixer/issues/28)) ([48e824c](https://github.com/fvoska/rtsp-mixer/commit/48e824c5a851c3d7184cc5141005838414d43368))

## [1.7.0](https://github.com/fvoska/rtsp-mixer/compare/v1.6.0...v1.7.0) (2026-07-23)


### Features

* **monitoring:** quick-add cameras to a live session ([#25](https://github.com/fvoska/rtsp-mixer/issues/25)) ([7831f29](https://github.com/fvoska/rtsp-mixer/commit/7831f290bc38f5a8707057579ac06e95634bb54d))


### Documentation

* **conventions:** mandate deriving PR title/description from all branch commits ([#26](https://github.com/fvoska/rtsp-mixer/issues/26)) ([2e6bd49](https://github.com/fvoska/rtsp-mixer/commit/2e6bd497c09ab9725d5c7317da088f853ca9e70c))

## [1.6.0](https://github.com/fvoska/rtsp-mixer/compare/v1.5.1...v1.6.0) (2026-07-23)


### Features

* **monitoring:** polish camera card alignment and animate state transitions ([#23](https://github.com/fvoska/rtsp-mixer/issues/23)) ([cd07ded](https://github.com/fvoska/rtsp-mixer/commit/cd07ded20d95c5cfcc4942b5528529f6dc73b450))

## [1.5.1](https://github.com/fvoska/rtsp-mixer/compare/v1.5.0...v1.5.1) (2026-07-23)


### Bug Fixes

* **monitoring:** point stream candidates at the configured console host ([#21](https://github.com/fvoska/rtsp-mixer/issues/21)) ([7990cee](https://github.com/fvoska/rtsp-mixer/commit/7990cee2ff4f67c65bfce28c5eef585b8d62269b))

## [1.5.0](https://github.com/fvoska/rtsp-mixer/compare/v1.4.0...v1.5.0) (2026-07-23)


### Features

* **monitoring:** redesign camera card with status banner for problem states ([#19](https://github.com/fvoska/rtsp-mixer/issues/19)) ([5a17b7f](https://github.com/fvoska/rtsp-mixer/commit/5a17b7f5c4d3a18bae91b367cdc94fc701f371c8))

## [1.4.0](https://github.com/fvoska/rtsp-mixer/compare/v1.3.0...v1.4.0) (2026-07-23)


### Features

* **connectivity:** add remote URL fallback for console and cameras ([#17](https://github.com/fvoska/rtsp-mixer/issues/17)) ([b361715](https://github.com/fvoska/rtsp-mixer/commit/b361715431168720b5b243a4d4262d10c234017d))

## [1.3.0](https://github.com/fvoska/rtsp-mixer/compare/v1.2.1...v1.3.0) (2026-07-22)


### Features

* **help:** add Help & Setup page with UniFi API key and Reolink/Tapo RTSP guides ([9045777](https://github.com/fvoska/rtsp-mixer/commit/90457778d5bd750f7e3717211054e593ca90e75f))


### Bug Fixes

* **monitoring:** card text wrapping, toolbar overflow, and shell remount churn ([ea6bea7](https://github.com/fvoska/rtsp-mixer/commit/ea6bea77e4148399f3715a12d1acd74a76c4db05))
* **monitoring:** stop card text wrapping and toolbar overflow on phones ([a71a3d7](https://github.com/fvoska/rtsp-mixer/commit/a71a3d7872cbbeb87cde6bd892ec1a9d18ca98d6))
* **nav:** migrate shell to StatefulShellRoute.indexedStack ([b8e3433](https://github.com/fvoska/rtsp-mixer/commit/b8e34339a7c040a80bd89da2caf4c376e00db9d7))


### Documentation

* require Conventional Commits PR titles in CLAUDE.md ([7b2e749](https://github.com/fvoska/rtsp-mixer/commit/7b2e749a8968f84f159ac2a4cb7454af73229b0a))

## [1.2.1](https://github.com/fvoska/rtsp-mixer/compare/v1.2.0...v1.2.1) (2026-07-22)


### Bug Fixes

* clear media notification on every stop path ([953f7eb](https://github.com/fvoska/rtsp-mixer/commit/953f7ebabab3d80e31a4b187de5583265edd5c12))
* clear media notification on every stop path ([7d72103](https://github.com/fvoska/rtsp-mixer/commit/7d721035ea3fae12710c3661724b7626d1ed77d3))
* **monitoring:** stop gray screen on start — type the live-view AsyncValue ([693eeea](https://github.com/fvoska/rtsp-mixer/commit/693eeeac2d9911476bb95a00bdd49d896a1bff06))
* **monitoring:** stop gray screen on start — type the live-view AsyncValue ([f0bef7f](https://github.com/fvoska/rtsp-mixer/commit/f0bef7f7e8794f85d1418d3d7743344d476d6c68))

## [1.2.0](https://github.com/fvoska/rtsp-mixer/compare/v1.1.0...v1.2.0) (2026-07-20)


### Features

* **01-01:** scaffold Flutter project with dependencies and macOS config ([da4fde6](https://github.com/fvoska/rtsp-mixer/commit/da4fde6f8ba296092c6995f6c393ac17fe5e7e45))
* **01-02:** add login screen with form validation and SSL certificate dialog ([ecafb12](https://github.com/fvoska/rtsp-mixer/commit/ecafb120bca7dbf6e461364575448cf0348c4c8b))
* **01-02:** implement Protect API client, camera models, and Dio factory ([27d63e2](https://github.com/fvoska/rtsp-mixer/commit/27d63e23df7c0488430028eb6266929cb149481f))
* **01-03:** build camera list screen, GoRouter navigation, and wire login screen to providers ([63b4df2](https://github.com/fvoska/rtsp-mixer/commit/63b4df244f63c7e80f6d6cc2bf72f8290fed36e7))
* **01-03:** implement secure storage, auth provider with auto-connect, and camera provider with selection persistence ([cb58bc8](https://github.com/fvoska/rtsp-mixer/commit/cb58bc8a29fc6f519d72a798fe8538c917bde07e))
* **02-01:** add media_kit dependencies and RTSP/pan helper functions with tests ([32eb18f](https://github.com/fvoska/rtsp-mixer/commit/32eb18f7d65ebee7ec0d3e0ea50f41ff90cbc4ec))
* **02-01:** add player state model and initialize MediaKit in main.dart ([0de33dd](https://github.com/fvoska/rtsp-mixer/commit/0de33dd49e3f3d6e4b3244592df36484c82627be))
* **02-02:** add audio player Riverpod provider with Player lifecycle management ([b3481b9](https://github.com/fvoska/rtsp-mixer/commit/b3481b93512bed6d2fe4440450de5905d90bb72e))
* **02-02:** build monitoring screen UI with volume/pan sliders and stop button ([cb535cc](https://github.com/fvoska/rtsp-mixer/commit/cb535cc3c61fad1d60c6e788ab8b26355357d284))
* **03-01:** create foreground service module and wire app entry point ([2327912](https://github.com/fvoska/rtsp-mixer/commit/2327912fee405dfeb99e64af1ed86958a8d00ed3))
* **03-02:** add audio_service AudioHandler for MediaSession lock screen controls ([955a0b1](https://github.com/fvoska/rtsp-mixer/commit/955a0b157ae53f4b9b6cc922cce7b46c20ea3b85))
* **03-02:** wire foreground service to monitoring lifecycle with toggle and D-06 ([3a5896f](https://github.com/fvoska/rtsp-mixer/commit/3a5896f5fb05ee90617dfdfcb4bfe0343df3bbe1))
* **04-01:** ReconnectSupervisor — exponential backoff + dedup + retry-forever ([2942ecd](https://github.com/fvoska/rtsp-mixer/commit/2942ecd472b7a185225c64fef0b60da8d433324d))
* **04-01:** scaffold reconnect foundation — enum + health events + test stubs ([a0dff66](https://github.com/fvoska/rtsp-mixer/commit/a0dff661530e2b4f07a84d765f135d4c776b75be))
* **04-01:** wire ReconnectSupervisor + HealthEvents into AudioPlayerNotifier ([757f50e](https://github.com/fvoska/rtsp-mixer/commit/757f50e2b28fe7123951e1497472818e0dab114c))
* **04-02:** add ZombieWatchdog service with quorum signal detection ([3b86e0f](https://github.com/fvoska/rtsp-mixer/commit/3b86e0f544584eba053acdb4b46941d9aca60d1c))
* **04-02:** wire ZombieWatchdog into AudioPlayerNotifier ([02388e9](https://github.com/fvoska/rtsp-mixer/commit/02388e9ac45305cbe6e9a61c41d765d9a3b3a03d))
* **04-03:** render reconnecting state on CameraAudioCard ([264993c](https://github.com/fvoska/rtsp-mixer/commit/264993c70d0a4c0a59cd52b3a30b2d1b7a3a3062))
* **04-04:** LocalNotificationsManager + ConnectivityListener services ([2bf0968](https://github.com/fvoska/rtsp-mixer/commit/2bf0968d7bcd42424689fe2a6bce7de9c56c13a9))
* **04-04:** wire AlertPolicy + ConnectivityListener into AudioPlayerNotifier ([e9fa755](https://github.com/fvoska/rtsp-mixer/commit/e9fa7555785fa733625892da76d2ebadb1a3c5f9))
* **04-05:** add AppBar health-summary icon on MonitoringScreen (MNTR-01) ([bb8f04d](https://github.com/fvoska/rtsp-mixer/commit/bb8f04dc6e617a3e9b8a4407ea09765b4fe953af))
* **04-05:** add HealthSummaryScreen with per-camera + event log (MNTR-01) ([bcd012c](https://github.com/fvoska/rtsp-mixer/commit/bcd012cc30999cf241a44c19a4e989eb01065321))
* **260524-ffx:** guard direct FlutterForegroundTask calls in main.dart and app.dart ([c8ce6dc](https://github.com/fvoska/rtsp-mixer/commit/c8ce6dc14fab36a444192ba92c2b3215b288688c))
* **260524-ffx:** guard FlutterForegroundTask permission calls in MonitoringScreen ([92d49fe](https://github.com/fvoska/rtsp-mixer/commit/92d49fe60da51918cf558b7f76c3dcf572e881db))
* **260524-ffx:** make ForegroundServiceManager and audioHandlerProvider no-ops on non-Android ([ae8b4ca](https://github.com/fvoska/rtsp-mixer/commit/ae8b4ca391f3c34212eaa9e6fcb75ed263a59b36))
* add live log viewer screen with filtering and color coding ([7b2ffa6](https://github.com/fvoska/rtsp-mixer/commit/7b2ffa6be4189d803b69dfd82ad512d1fe38c4ff))
* add logging to all user interactions and state changes ([8f55b41](https://github.com/fvoska/rtsp-mixer/commit/8f55b413c911835eb1114835b91d4b6ecc880d2d))
* add settings panel with RTSP/buffer config and global debug menu ([769ef9e](https://github.com/fvoska/rtsp-mixer/commit/769ef9e07c9727d8cd241c1b191f4999bfc1a28d))
* auto-resume monitoring on app restart ([9052c3c](https://github.com/fvoska/rtsp-mixer/commit/9052c3c5b8583c7385b2c7e0800e96c37fb55e4c))
* cache cameras for instant startup with background refresh ([3308eb0](https://github.com/fvoska/rtsp-mixer/commit/3308eb0ed3beb205cce20f59a529a85b6a8def10))
* **cameras:** manual RTSP cameras + skip-Unifi setup for non-Unifi users ([02035da](https://github.com/fvoska/rtsp-mixer/commit/02035da57cbf505862309abb7a6ccbfbf2f362fb))
* **cameras:** manual RTSP cameras + skip-Unifi setup for non-Unifi users ([a35b97e](https://github.com/fvoska/rtsp-mixer/commit/a35b97eac0602d369eacde13b1dfe4acadfadad5))
* instant startup from cache, validate credentials in background ([f20c2b0](https://github.com/fvoska/rtsp-mixer/commit/f20c2b0369f57c1b68761a3b237550c97f764771))
* **monitoring:** raise session history cap from 10 to 100 ([16e97ee](https://github.com/fvoska/rtsp-mixer/commit/16e97ee18b4b79902808c171897c0a9e4ef4fa83))
* **nav:** shell with bottom NavigationBar + sessions list ([b456006](https://github.com/fvoska/rtsp-mixer/commit/b456006e1fe6108b40586022d4a86607df0980e8))
* notification pause button with atomic muteAll/unmuteAll ([c400b37](https://github.com/fvoska/rtsp-mixer/commit/c400b37deb02fb230f381d9d50bf948ce4210427))
* persist volume and mute state across app restarts ([57b35a6](https://github.com/fvoska/rtsp-mixer/commit/57b35a6a3f59423728d000a0cdd52ce0625c9b7e))
* **quick-260516-vgb-01:** allow more than 2 cameras with performance warning ([2963cba](https://github.com/fvoska/rtsp-mixer/commit/2963cba5a38e9785728e895441967fcef3cb9313))
* retry on 429 rate limiting with exponential backoff ([9a75b54](https://github.com/fvoska/rtsp-mixer/commit/9a75b5449e03d574ac5acab13452947c92a87593))
* RTSPS streaming, video preview, debug info, activity detection, accessibility ([29b8774](https://github.com/fvoska/rtsp-mixer/commit/29b8774e891dfd7bffe824758bab2d2fdb8f235f))
* **session-history:** persist sessions across restart ([b7a0922](https://github.com/fvoska/rtsp-mixer/commit/b7a09225c9b3ee3b49cf43226cdef42f0e57b444))
* **session-history:** persistent active-session mini-bar ([3f5f0c6](https://github.com/fvoska/rtsp-mixer/commit/3f5f0c62ac712727bb86fe29015ae51ab7a74ae3))
* **settings:** move settings out of floating FAB into a Settings tab ([eef6061](https://github.com/fvoska/rtsp-mixer/commit/eef6061659d8f3d3ae8f9951a3e9785471a76ea7))
* **ui:** responsive layout for tablet and desktop ([53a5e56](https://github.com/fvoska/rtsp-mixer/commit/53a5e565fb49525ba37e27fa92193da71c011e16))
* use platform secure storage with in-memory fallback ([d40005f](https://github.com/fvoska/rtsp-mixer/commit/d40005ff210ab490e82249a0e96f859ecc82142e))


### Bug Fixes

* **02:** resolve typography scale to 4 sizes and improve copywriting ([a775576](https://github.com/fvoska/rtsp-mixer/commit/a7755763d8fd1995480dc2b62c1c8f374922119e))
* **03:** revise plans based on checker feedback ([a324f3e](https://github.com/fvoska/rtsp-mixer/commit/a324f3e655a0d88ff7389ca791b643f9b7088921))
* **04:** address code-review findings — CR-01, CR-02, WR-01..03, IN-01 ([0a705a3](https://github.com/fvoska/rtsp-mixer/commit/0a705a341d6222a7498ac441ec05f122966fd6cc))
* **04:** preserve video preview state across supervisor reconnects ([0588861](https://github.com/fvoska/rtsp-mixer/commit/05888611f274d69ef295475e67d6fdfb3c8bf950))
* add timeout and debug logging to camera wait loop on resume ([42d75c3](https://github.com/fvoska/rtsp-mixer/commit/42d75c3ef45b6603a0278f7031dd69affb0228c2))
* **android:** enable core library desugaring for flutter_local_notifications ([e9228a8](https://github.com/fvoska/rtsp-mixer/commit/e9228a8e3fc65a17fd0d7201edeb1188fad80b1f))
* **auth:** wipe stale Keychain on first launch after reinstall ([7220310](https://github.com/fvoska/rtsp-mixer/commit/72203104dcbd9f5e50b9d17393e18403d0815362))
* await camera loading in AuthNotifier instead of polling in UI ([3a93667](https://github.com/fvoska/rtsp-mixer/commit/3a93667bd5d349d462850fa2290aaf5ded34eced))
* default to lowest quality stream since audio is identical across all ([e11490c](https://github.com/fvoska/rtsp-mixer/commit/e11490cd10df38d25308078d4ac861f4b4dda500))
* extend AudioServiceActivity for audio_service compatibility ([44652ef](https://github.com/fvoska/rtsp-mixer/commit/44652efb4b54a75f12aca6970507a9b7f8b028ce))
* init communication port after WidgetsFlutterBinding ([b1adcab](https://github.com/fvoska/rtsp-mixer/commit/b1adcab10e685cc874308c96ad6639c7f0f0456d))
* log RTSPS URL count in cached cameras for debugging ([80d9fc8](https://github.com/fvoska/rtsp-mixer/commit/80d9fc8298bc65c6cfc813b0b07413e46d6a1bac))
* **macos:** remove keychain-access-groups from debug entitlements ([9326551](https://github.com/fvoska/rtsp-mixer/commit/932655178cc96fa3a4205c1de99be63d7b194a18))
* mock getRtspsUrls in camera provider tests to avoid real API calls ([a0903cc](https://github.com/fvoska/rtsp-mixer/commit/a0903cc86e92e43748f78eb76852957baded3338))
* **monitoring:** always-on stop, drift resync, header consistency ([b018fd6](https://github.com/fvoska/rtsp-mixer/commit/b018fd60a335835b205929374dc21e234bc321bf))
* **monitoring:** color the session banner by stream health ([c40c8d4](https://github.com/fvoska/rtsp-mixer/commit/c40c8d45a35cf3df8d6f6e758bdb714674e0bcf3))
* **monitoring:** drop '2 recommended' from picker header ([e2a509a](https://github.com/fvoska/rtsp-mixer/commit/e2a509a219a33d69d260513247fa832b2e72f873))
* **monitoring:** serialize lifecycle ops so Stop wins over settings restart ([9e5ee66](https://github.com/fvoska/rtsp-mixer/commit/9e5ee66afe7ee4ade6e5c823589a628099f70fd8))
* **monitoring:** unify stop, inline picker, settings cleanup ([187b4d1](https://github.com/fvoska/rtsp-mixer/commit/187b4d13e453ac10adcf5b16a7d87cad947b57a3))
* move foreground service callback to App level for reliable delivery ([ce83af5](https://github.com/fvoska/rtsp-mixer/commit/ce83af5f1be9d3e260c438b229463a9957159d38))
* **nav:** show tab bar before monitoring + open session detail on tap ([890e824](https://github.com/fvoska/rtsp-mixer/commit/890e824477065a3bbed4bc2863905c5c5d7c04ab))
* notification toggle not working — use strings for cross-isolate messaging ([67e0d7e](https://github.com/fvoska/rtsp-mixer/commit/67e0d7e934241543d278cd1249d908d3ac7822c3))
* prevent defunct widget state updates on monitoring screen dispose ([de2e570](https://github.com/fvoska/rtsp-mixer/commit/de2e570e12b1bf062b74f038019b6ec629ff259e))
* prevent duplicate camera loads and API rate limiting (429) ([c41f2ec](https://github.com/fvoska/rtsp-mixer/commit/c41f2ecf15f097a72e16465db5426373afd51467))
* remove broken notification pause button and all cross-isolate messaging ([f823458](https://github.com/fvoska/rtsp-mixer/commit/f823458cc71e886b5ff72640b8c01f58a15e8ade))
* request notification and battery optimization permissions on Android 13+ ([a0bf0e4](https://github.com/fvoska/rtsp-mixer/commit/a0bf0e41f76fde2e0ce68f0a2cfaaf843d46d09e))
* reuse cached RTSPS URLs to avoid API rate limiting on restart ([094b9b5](https://github.com/fvoska/rtsp-mixer/commit/094b9b5526966342fa9f9ce96a870d55c46519ee))
* revert to audio-pts based metering, remove broken bitrate/ebur128 approaches ([faf1018](https://github.com/fvoska/rtsp-mixer/commit/faf10183e663b88936da0392c72ad06fbd004f88))
* rewrite router redirect to properly resume monitoring on restart ([6c2f5e9](https://github.com/fvoska/rtsp-mixer/commit/6c2f5e9ee76ab5fa212049f6290919e9a523ebf0))
* serve cached cameras immediately, refresh from API in background ([a4b60b1](https://github.com/fvoska/rtsp-mixer/commit/a4b60b1b366bae49837efc5b77b0d04df001d7cd))
* show Resume button in notification when audio is paused ([20a0e56](https://github.com/fvoska/rtsp-mixer/commit/20a0e56772aac9e87e23d366f04f288271738668))
* start on login screen instead of flashing empty camera list ([6a144a8](https://github.com/fvoska/rtsp-mixer/commit/6a144a8284e611b42677c598f1c97d807231b5eb))
* **ui-spec:** resolve checker issues in phase 1 UI contract ([2f6d41d](https://github.com/fvoska/rtsp-mixer/commit/2f6d41d5e243ed40a3e759c3367b2040fbd3028b))
* video toggle no longer gets stuck in Connecting state ([e36cbfe](https://github.com/fvoska/rtsp-mixer/commit/e36cbfedb00b69505bc4bf56978ff251705b46a8))
* wait for RTSPS URLs before starting monitoring on resume ([2f50f45](https://github.com/fvoska/rtsp-mixer/commit/2f50f452c77ad55cc7eda5f19857da32c05ff6f2))
* **windows:** init local notifications, force plain RTSP, silence EGL spam ([118b03b](https://github.com/fvoska/rtsp-mixer/commit/118b03b6e485ffccafe0acc2704142ce581454cf))
* **windows:** silence experimental coroutine deprecation in MSVC ([c41838a](https://github.com/fvoska/rtsp-mixer/commit/c41838a8d8de15e6898357e22fb64888943c974e))


### Refactors

* **notifications:** migrate to flutter_local_notifications v21 API ([7189210](https://github.com/fvoska/rtsp-mixer/commit/718921033cb6a1b13b45c871221e5c6195733941))
* rename app to RTSP Mixer with tech.voska.rtsp_mixer application ID ([2f214c0](https://github.com/fvoska/rtsp-mixer/commit/2f214c0055057760a8c8b4bf6273d10deff5aaf2))
* rewrite Phase 1 with official Protect API and API key auth ([e1cff74](https://github.com/fvoska/rtsp-mixer/commit/e1cff74b2415b8fb8f1c715c553d24fb24fd16c4))


### Documentation

* **01-01:** complete project scaffold plan ([4a193e3](https://github.com/fvoska/rtsp-mixer/commit/4a193e3f635cd2cd80810297e9b594277f76b985))
* **01-02:** complete Protect API client & login screen plan ([87fa5cb](https://github.com/fvoska/rtsp-mixer/commit/87fa5cbe9833005b82cf6eee0b5ebb5502a298d2))
* **01-03:** add summary for state management and navigation plan (checkpoint pending) ([aed774a](https://github.com/fvoska/rtsp-mixer/commit/aed774a2c0e6a227cd5ace149d7ce72306d2c4bd))
* **01:** add phase 1 verification report (3/4 passed) ([34d6ef0](https://github.com/fvoska/rtsp-mixer/commit/34d6ef016323e036f3ca9eb5f37bef39f51c8dcd))
* **01:** capture phase context ([e45c2f8](https://github.com/fvoska/rtsp-mixer/commit/e45c2f84ab072c2ebf99f2948e351c0d35bfc26e))
* **01:** create phase plan ([ed4a43f](https://github.com/fvoska/rtsp-mixer/commit/ed4a43f0acd198390f5166da0bbda7dbf9116843))
* **01:** research phase domain ([b638195](https://github.com/fvoska/rtsp-mixer/commit/b638195f039079b5456fd71ad3dfb52c3fcc5ff8))
* **01:** UI design contract ([382f414](https://github.com/fvoska/rtsp-mixer/commit/382f414dfad854b20b363a166a2aa3bbd20ce3d4))
* **01:** UI design contract and state update ([34d3442](https://github.com/fvoska/rtsp-mixer/commit/34d3442f3ee5e4a0c63ed381eee3519c62f96b9e))
* **02-01:** complete media kit foundation plan ([23b0c0a](https://github.com/fvoska/rtsp-mixer/commit/23b0c0aea12b86b094ccb9d5475d3947d536ff0d))
* **02-02:** complete RTSP audio player and monitoring UI plan (checkpoint pending) ([63d1f03](https://github.com/fvoska/rtsp-mixer/commit/63d1f037b25c6d384761bbc4b40c4d0e13434873))
* **02:** create phase 2 plans for RTSP audio streaming ([7dfcf1d](https://github.com/fvoska/rtsp-mixer/commit/7dfcf1d80d9003b5f093ddd56ca36ac43328de18))
* **02:** record UI-SPEC approval in state ([3344277](https://github.com/fvoska/rtsp-mixer/commit/33442770df68486538928c40ff419eef066c52ba))
* **02:** research phase domain - RTSP audio streaming ([3bacba6](https://github.com/fvoska/rtsp-mixer/commit/3bacba610c1af2f272b5ea2ae11ea33beda57e5b))
* **02:** sync validation strategy with plan file paths ([31e1623](https://github.com/fvoska/rtsp-mixer/commit/31e16233df00d1c15787212ba53dd5aac654f5c1))
* **02:** UI design contract for RTSP audio streaming phase ([9060704](https://github.com/fvoska/rtsp-mixer/commit/90607048d0d48c31844efb88ace17e2236829ecd))
* **03-01:** complete Android foreground service infrastructure plan ([f0c30aa](https://github.com/fvoska/rtsp-mixer/commit/f0c30aa78d37f24eadda0ba20bbd8eabe6afbe64))
* **03-02:** complete foreground service lifecycle integration plan ([2078344](https://github.com/fvoska/rtsp-mixer/commit/2078344a4632f61bf725893a3897d6d41bae18a6))
* **03:** add phase verification report ([30336ef](https://github.com/fvoska/rtsp-mixer/commit/30336ef17a5b3f8b3ccee6e7d8239f9b1f204875))
* **03:** add validation strategy ([bae0ec2](https://github.com/fvoska/rtsp-mixer/commit/bae0ec2b8ed7c01b4c03d589c5d90d8e38f5e53b))
* **03:** capture phase context ([0bdf8a8](https://github.com/fvoska/rtsp-mixer/commit/0bdf8a84a267ba0816c6a5048a2e692347e0ff0d))
* **03:** create phase plan for Android background operation ([b7badc8](https://github.com/fvoska/rtsp-mixer/commit/b7badc88be7b0e0bcf3f7910108a5cea0f08f6dc))
* **03:** research Android background operation domain ([2dbb9fe](https://github.com/fvoska/rtsp-mixer/commit/2dbb9fe237f9a08d1dda26b1b3a9d0030337e555))
* **04-01:** complete reconnect-core plan ([f471646](https://github.com/fvoska/rtsp-mixer/commit/f47164695d70324b2db6baa7075e4f1c6e7252d4))
* **04-02,04-05:** add SUMMARY.md files completed inline ([6b60792](https://github.com/fvoska/rtsp-mixer/commit/6b607923800e4931c3d75340181953e9b85c9948))
* **04-03:** complete connection-status-ui plan ([0f71ed7](https://github.com/fvoska/rtsp-mixer/commit/0f71ed7eb25841f76b9d3aa91d4357bd86a47b0f))
* **04:** capture phase context ([e2fcff2](https://github.com/fvoska/rtsp-mixer/commit/e2fcff2047b6dd695e7a091a0442c082c1d3314b))
* **04:** research reliability + overnight monitoring phase ([9b62361](https://github.com/fvoska/rtsp-mixer/commit/9b623611bc710cfa43fe30a48a2fcbab48064cae))
* **04:** UI design contract for reliability + overnight monitoring ([6e717c8](https://github.com/fvoska/rtsp-mixer/commit/6e717c8ff91e555b34a78d96c9daed26a0a66406))
* **260516-vgb:** pre-dispatch plan for allow more than 2 cameras with performance warning ([4c24f63](https://github.com/fvoska/rtsp-mixer/commit/4c24f63fee155dc1b58129a425702690cc4b7c71))
* **260524-ffx:** pre-dispatch plan for Guard Android-only call sites for Windows desktop compatibility ([c9edbe7](https://github.com/fvoska/rtsp-mixer/commit/c9edbe7bfbf7e0c75bfe3da978360b0b2715d7f2))
* add STRM-03 stereo panning requirement to Phase 2 ([67973ee](https://github.com/fvoska/rtsp-mixer/commit/67973eec679c9fcf7f9ea079be12a3c044917604))
* complete project research ([c1c5ef7](https://github.com/fvoska/rtsp-mixer/commit/c1c5ef754cffa92d99742a51b6e049b0faa0c9f9))
* create roadmap (4 phases) ([9ef17fd](https://github.com/fvoska/rtsp-mixer/commit/9ef17fd2409ef2d528738a2d9f8283076d5fb69f))
* define v1 requirements ([4f1fc5f](https://github.com/fvoska/rtsp-mixer/commit/4f1fc5f16ba08c2debe564109cbf7c99daf2d97b))
* initialize project ([06520f8](https://github.com/fvoska/rtsp-mixer/commit/06520f8d865bb2c5c09eecde60f2bb9a85c56106))
* **notes:** capture overnight observations ([b03e86f](https://github.com/fvoska/rtsp-mixer/commit/b03e86f9fb26b75a4073d85c14742adeb1808591))
* **phase-03:** complete phase execution ([63dada0](https://github.com/fvoska/rtsp-mixer/commit/63dada09eb54d91a5eab48490451bc4e61b5dac1))
* **phase-04:** 04-04 SUMMARY + roadmap tick after wave 3 ([ef9ea5d](https://github.com/fvoska/rtsp-mixer/commit/ef9ea5db3827c20f9ba8c845b140d9de08561f01))
* **phase-04:** add validation strategy ([b955f7d](https://github.com/fvoska/rtsp-mixer/commit/b955f7d807c5bf1d58c7bc2925046a922c817f7a))
* **phase-04:** commit plans and tracking before execution ([7a6ed6b](https://github.com/fvoska/rtsp-mixer/commit/7a6ed6bd5719037fae5c7d0742461a8b75cbdf3d))
* **phase-04:** update tracking after wave 1 ([af7bb78](https://github.com/fvoska/rtsp-mixer/commit/af7bb78d4fe441a4323379530e88d1e0a962d519))
* **phase-04:** update tracking after wave 2 ([b70d9d0](https://github.com/fvoska/rtsp-mixer/commit/b70d9d04fc09c9d19c16a4267dbb08ea47c9b3b5))
* **phase-1:** add validation strategy ([39e3e48](https://github.com/fvoska/rtsp-mixer/commit/39e3e484921e2c8a549438e396170ccfaef46aff))
* **phase-2:** add validation strategy ([9808e9b](https://github.com/fvoska/rtsp-mixer/commit/9808e9bc9f80db8ebaafbcf17e3242ffc0fe5d9b))
* **planning:** record quick task 260514-siv (session history) ([1a6cc67](https://github.com/fvoska/rtsp-mixer/commit/1a6cc67f85789e746ddd56103cceb12710303720))
* **quick-260516-vgb:** allow more than 2 cameras with performance warning ([0807281](https://github.com/fvoska/rtsp-mixer/commit/0807281bc3d04ae76e66aa48616bda350902b882))
* **quick-260524-ffx:** Guard Android-only call sites for Windows desktop compatibility ([a3ef241](https://github.com/fvoska/rtsp-mixer/commit/a3ef241b06b9acd2a2086c90b29214d9dab3e937))
* **state:** record phase 1 context session ([4d6da2e](https://github.com/fvoska/rtsp-mixer/commit/4d6da2ef46ecdee2880723f9eb7155a34dd68e01))
* **state:** record phase 3 context session ([ed29765](https://github.com/fvoska/rtsp-mixer/commit/ed297658baebc42c72cef4683021c59cd215e790))
* **state:** record phase 4 context session ([d1dd2f2](https://github.com/fvoska/rtsp-mixer/commit/d1dd2f29a4feb5855139b52e109ac5ffb8663e32))
* **state:** record phase 4 UI-SPEC session ([c87f1b6](https://github.com/fvoska/rtsp-mixer/commit/c87f1b64b02be66875ff290d8bbec0bfdd81a7e5))
* **state:** update state for phase 3 execution start ([20ac648](https://github.com/fvoska/rtsp-mixer/commit/20ac648ea7a51dccc7dcfce01e379dc3ad5f8295))


### Chores

* **03-01:** add foreground service dependencies and configure Android platform ([9f2f4f6](https://github.com/fvoska/rtsp-mixer/commit/9f2f4f695c5626f0894a4024885fc4822b6bc656))
* add project config ([aaf801f](https://github.com/fvoska/rtsp-mixer/commit/aaf801f633b75853b046ffc1056d4c6844d38ddd))
* **android:** bump toolchain for flutter_local_notifications 21 ([c6aca87](https://github.com/fvoska/rtsp-mixer/commit/c6aca87d81c6aff3e8f967a66db4e174d4152378))
* **deps:** bump direct deps to latest compatible versions ([608204a](https://github.com/fvoska/rtsp-mixer/commit/608204a3d9f122275001782aa185b9a19a35c09d))
* **linux:** scaffold Linux desktop platform ([137e910](https://github.com/fvoska/rtsp-mixer/commit/137e910345770ac1a87ec34aa35e9ad7a8b793b5))
* **macos:** enable keychain entitlement and configure signing ([baf916f](https://github.com/fvoska/rtsp-mixer/commit/baf916fc934e23b1699a46700ab9cec5dd1d8d07))
* **main:** release 1.1.0 ([96d4af8](https://github.com/fvoska/rtsp-mixer/commit/96d4af8a928825e95746cc352ac05b087e33129e))
* **main:** release 1.1.0 ([1126b11](https://github.com/fvoska/rtsp-mixer/commit/1126b11d77c3c50f91ab610f22cddb26456afdab))
* merge executor worktree (worktree-agent-a5b89d5d) ([261bee9](https://github.com/fvoska/rtsp-mixer/commit/261bee9559315889ab561a3982ca0447f1fd179d))
* merge executor worktree (worktree-agent-a72b0026) — plan 04-05 ([d981a75](https://github.com/fvoska/rtsp-mixer/commit/d981a7510bbdafac2e7d857407ec7887a8d16808))
* merge executor worktree (worktree-agent-aa03ab63) — plan 04-02 task 1 ([5f30009](https://github.com/fvoska/rtsp-mixer/commit/5f300099832aa17ecf04e40c0e08779ed1e4c3a9))
* stop tracking generated plugin registrants on macos/windows ([a835cd2](https://github.com/fvoska/rtsp-mixer/commit/a835cd2cae682e999751123120ed15cff78008da))
* **windows:** scaffold Windows desktop platform ([05e7cce](https://github.com/fvoska/rtsp-mixer/commit/05e7cce05cedde53af856eb2f64050408edfcbea))

## [1.1.0](https://github.com/fvoska/rtsp-mixer/compare/v1.0.0...v1.1.0) (2026-05-24)


### Features

* **01-01:** scaffold Flutter project with dependencies and macOS config ([da4fde6](https://github.com/fvoska/rtsp-mixer/commit/da4fde6f8ba296092c6995f6c393ac17fe5e7e45))
* **01-02:** add login screen with form validation and SSL certificate dialog ([ecafb12](https://github.com/fvoska/rtsp-mixer/commit/ecafb120bca7dbf6e461364575448cf0348c4c8b))
* **01-02:** implement Protect API client, camera models, and Dio factory ([27d63e2](https://github.com/fvoska/rtsp-mixer/commit/27d63e23df7c0488430028eb6266929cb149481f))
* **01-03:** build camera list screen, GoRouter navigation, and wire login screen to providers ([63b4df2](https://github.com/fvoska/rtsp-mixer/commit/63b4df244f63c7e80f6d6cc2bf72f8290fed36e7))
* **01-03:** implement secure storage, auth provider with auto-connect, and camera provider with selection persistence ([cb58bc8](https://github.com/fvoska/rtsp-mixer/commit/cb58bc8a29fc6f519d72a798fe8538c917bde07e))
* **02-01:** add media_kit dependencies and RTSP/pan helper functions with tests ([32eb18f](https://github.com/fvoska/rtsp-mixer/commit/32eb18f7d65ebee7ec0d3e0ea50f41ff90cbc4ec))
* **02-01:** add player state model and initialize MediaKit in main.dart ([0de33dd](https://github.com/fvoska/rtsp-mixer/commit/0de33dd49e3f3d6e4b3244592df36484c82627be))
* **02-02:** add audio player Riverpod provider with Player lifecycle management ([b3481b9](https://github.com/fvoska/rtsp-mixer/commit/b3481b93512bed6d2fe4440450de5905d90bb72e))
* **02-02:** build monitoring screen UI with volume/pan sliders and stop button ([cb535cc](https://github.com/fvoska/rtsp-mixer/commit/cb535cc3c61fad1d60c6e788ab8b26355357d284))
* **03-01:** create foreground service module and wire app entry point ([2327912](https://github.com/fvoska/rtsp-mixer/commit/2327912fee405dfeb99e64af1ed86958a8d00ed3))
* **03-02:** add audio_service AudioHandler for MediaSession lock screen controls ([955a0b1](https://github.com/fvoska/rtsp-mixer/commit/955a0b157ae53f4b9b6cc922cce7b46c20ea3b85))
* **03-02:** wire foreground service to monitoring lifecycle with toggle and D-06 ([3a5896f](https://github.com/fvoska/rtsp-mixer/commit/3a5896f5fb05ee90617dfdfcb4bfe0343df3bbe1))
* **04-01:** ReconnectSupervisor — exponential backoff + dedup + retry-forever ([2942ecd](https://github.com/fvoska/rtsp-mixer/commit/2942ecd472b7a185225c64fef0b60da8d433324d))
* **04-01:** scaffold reconnect foundation — enum + health events + test stubs ([a0dff66](https://github.com/fvoska/rtsp-mixer/commit/a0dff661530e2b4f07a84d765f135d4c776b75be))
* **04-01:** wire ReconnectSupervisor + HealthEvents into AudioPlayerNotifier ([757f50e](https://github.com/fvoska/rtsp-mixer/commit/757f50e2b28fe7123951e1497472818e0dab114c))
* **04-02:** add ZombieWatchdog service with quorum signal detection ([3b86e0f](https://github.com/fvoska/rtsp-mixer/commit/3b86e0f544584eba053acdb4b46941d9aca60d1c))
* **04-02:** wire ZombieWatchdog into AudioPlayerNotifier ([02388e9](https://github.com/fvoska/rtsp-mixer/commit/02388e9ac45305cbe6e9a61c41d765d9a3b3a03d))
* **04-03:** render reconnecting state on CameraAudioCard ([264993c](https://github.com/fvoska/rtsp-mixer/commit/264993c70d0a4c0a59cd52b3a30b2d1b7a3a3062))
* **04-04:** LocalNotificationsManager + ConnectivityListener services ([2bf0968](https://github.com/fvoska/rtsp-mixer/commit/2bf0968d7bcd42424689fe2a6bce7de9c56c13a9))
* **04-04:** wire AlertPolicy + ConnectivityListener into AudioPlayerNotifier ([e9fa755](https://github.com/fvoska/rtsp-mixer/commit/e9fa7555785fa733625892da76d2ebadb1a3c5f9))
* **04-05:** add AppBar health-summary icon on MonitoringScreen (MNTR-01) ([bb8f04d](https://github.com/fvoska/rtsp-mixer/commit/bb8f04dc6e617a3e9b8a4407ea09765b4fe953af))
* **04-05:** add HealthSummaryScreen with per-camera + event log (MNTR-01) ([bcd012c](https://github.com/fvoska/rtsp-mixer/commit/bcd012cc30999cf241a44c19a4e989eb01065321))
* **260524-ffx:** guard direct FlutterForegroundTask calls in main.dart and app.dart ([c8ce6dc](https://github.com/fvoska/rtsp-mixer/commit/c8ce6dc14fab36a444192ba92c2b3215b288688c))
* **260524-ffx:** guard FlutterForegroundTask permission calls in MonitoringScreen ([92d49fe](https://github.com/fvoska/rtsp-mixer/commit/92d49fe60da51918cf558b7f76c3dcf572e881db))
* **260524-ffx:** make ForegroundServiceManager and audioHandlerProvider no-ops on non-Android ([ae8b4ca](https://github.com/fvoska/rtsp-mixer/commit/ae8b4ca391f3c34212eaa9e6fcb75ed263a59b36))
* add live log viewer screen with filtering and color coding ([7b2ffa6](https://github.com/fvoska/rtsp-mixer/commit/7b2ffa6be4189d803b69dfd82ad512d1fe38c4ff))
* add logging to all user interactions and state changes ([8f55b41](https://github.com/fvoska/rtsp-mixer/commit/8f55b413c911835eb1114835b91d4b6ecc880d2d))
* add settings panel with RTSP/buffer config and global debug menu ([769ef9e](https://github.com/fvoska/rtsp-mixer/commit/769ef9e07c9727d8cd241c1b191f4999bfc1a28d))
* auto-resume monitoring on app restart ([9052c3c](https://github.com/fvoska/rtsp-mixer/commit/9052c3c5b8583c7385b2c7e0800e96c37fb55e4c))
* cache cameras for instant startup with background refresh ([3308eb0](https://github.com/fvoska/rtsp-mixer/commit/3308eb0ed3beb205cce20f59a529a85b6a8def10))
* instant startup from cache, validate credentials in background ([f20c2b0](https://github.com/fvoska/rtsp-mixer/commit/f20c2b0369f57c1b68761a3b237550c97f764771))
* **monitoring:** raise session history cap from 10 to 100 ([16e97ee](https://github.com/fvoska/rtsp-mixer/commit/16e97ee18b4b79902808c171897c0a9e4ef4fa83))
* **nav:** shell with bottom NavigationBar + sessions list ([b456006](https://github.com/fvoska/rtsp-mixer/commit/b456006e1fe6108b40586022d4a86607df0980e8))
* notification pause button with atomic muteAll/unmuteAll ([c400b37](https://github.com/fvoska/rtsp-mixer/commit/c400b37deb02fb230f381d9d50bf948ce4210427))
* persist volume and mute state across app restarts ([57b35a6](https://github.com/fvoska/rtsp-mixer/commit/57b35a6a3f59423728d000a0cdd52ce0625c9b7e))
* **quick-260516-vgb-01:** allow more than 2 cameras with performance warning ([2963cba](https://github.com/fvoska/rtsp-mixer/commit/2963cba5a38e9785728e895441967fcef3cb9313))
* retry on 429 rate limiting with exponential backoff ([9a75b54](https://github.com/fvoska/rtsp-mixer/commit/9a75b5449e03d574ac5acab13452947c92a87593))
* RTSPS streaming, video preview, debug info, activity detection, accessibility ([29b8774](https://github.com/fvoska/rtsp-mixer/commit/29b8774e891dfd7bffe824758bab2d2fdb8f235f))
* **session-history:** persist sessions across restart ([b7a0922](https://github.com/fvoska/rtsp-mixer/commit/b7a09225c9b3ee3b49cf43226cdef42f0e57b444))
* **session-history:** persistent active-session mini-bar ([3f5f0c6](https://github.com/fvoska/rtsp-mixer/commit/3f5f0c62ac712727bb86fe29015ae51ab7a74ae3))
* **settings:** move settings out of floating FAB into a Settings tab ([eef6061](https://github.com/fvoska/rtsp-mixer/commit/eef6061659d8f3d3ae8f9951a3e9785471a76ea7))
* **ui:** responsive layout for tablet and desktop ([53a5e56](https://github.com/fvoska/rtsp-mixer/commit/53a5e565fb49525ba37e27fa92193da71c011e16))
* use platform secure storage with in-memory fallback ([d40005f](https://github.com/fvoska/rtsp-mixer/commit/d40005ff210ab490e82249a0e96f859ecc82142e))


### Bug Fixes

* **02:** resolve typography scale to 4 sizes and improve copywriting ([a775576](https://github.com/fvoska/rtsp-mixer/commit/a7755763d8fd1995480dc2b62c1c8f374922119e))
* **03:** revise plans based on checker feedback ([a324f3e](https://github.com/fvoska/rtsp-mixer/commit/a324f3e655a0d88ff7389ca791b643f9b7088921))
* **04:** address code-review findings — CR-01, CR-02, WR-01..03, IN-01 ([0a705a3](https://github.com/fvoska/rtsp-mixer/commit/0a705a341d6222a7498ac441ec05f122966fd6cc))
* **04:** preserve video preview state across supervisor reconnects ([0588861](https://github.com/fvoska/rtsp-mixer/commit/05888611f274d69ef295475e67d6fdfb3c8bf950))
* add timeout and debug logging to camera wait loop on resume ([42d75c3](https://github.com/fvoska/rtsp-mixer/commit/42d75c3ef45b6603a0278f7031dd69affb0228c2))
* **android:** enable core library desugaring for flutter_local_notifications ([e9228a8](https://github.com/fvoska/rtsp-mixer/commit/e9228a8e3fc65a17fd0d7201edeb1188fad80b1f))
* **auth:** wipe stale Keychain on first launch after reinstall ([7220310](https://github.com/fvoska/rtsp-mixer/commit/72203104dcbd9f5e50b9d17393e18403d0815362))
* await camera loading in AuthNotifier instead of polling in UI ([3a93667](https://github.com/fvoska/rtsp-mixer/commit/3a93667bd5d349d462850fa2290aaf5ded34eced))
* default to lowest quality stream since audio is identical across all ([e11490c](https://github.com/fvoska/rtsp-mixer/commit/e11490cd10df38d25308078d4ac861f4b4dda500))
* extend AudioServiceActivity for audio_service compatibility ([44652ef](https://github.com/fvoska/rtsp-mixer/commit/44652efb4b54a75f12aca6970507a9b7f8b028ce))
* init communication port after WidgetsFlutterBinding ([b1adcab](https://github.com/fvoska/rtsp-mixer/commit/b1adcab10e685cc874308c96ad6639c7f0f0456d))
* log RTSPS URL count in cached cameras for debugging ([80d9fc8](https://github.com/fvoska/rtsp-mixer/commit/80d9fc8298bc65c6cfc813b0b07413e46d6a1bac))
* **macos:** remove keychain-access-groups from debug entitlements ([9326551](https://github.com/fvoska/rtsp-mixer/commit/932655178cc96fa3a4205c1de99be63d7b194a18))
* mock getRtspsUrls in camera provider tests to avoid real API calls ([a0903cc](https://github.com/fvoska/rtsp-mixer/commit/a0903cc86e92e43748f78eb76852957baded3338))
* **monitoring:** always-on stop, drift resync, header consistency ([b018fd6](https://github.com/fvoska/rtsp-mixer/commit/b018fd60a335835b205929374dc21e234bc321bf))
* **monitoring:** color the session banner by stream health ([c40c8d4](https://github.com/fvoska/rtsp-mixer/commit/c40c8d45a35cf3df8d6f6e758bdb714674e0bcf3))
* **monitoring:** drop '2 recommended' from picker header ([e2a509a](https://github.com/fvoska/rtsp-mixer/commit/e2a509a219a33d69d260513247fa832b2e72f873))
* **monitoring:** serialize lifecycle ops so Stop wins over settings restart ([9e5ee66](https://github.com/fvoska/rtsp-mixer/commit/9e5ee66afe7ee4ade6e5c823589a628099f70fd8))
* **monitoring:** unify stop, inline picker, settings cleanup ([187b4d1](https://github.com/fvoska/rtsp-mixer/commit/187b4d13e453ac10adcf5b16a7d87cad947b57a3))
* move foreground service callback to App level for reliable delivery ([ce83af5](https://github.com/fvoska/rtsp-mixer/commit/ce83af5f1be9d3e260c438b229463a9957159d38))
* **nav:** show tab bar before monitoring + open session detail on tap ([890e824](https://github.com/fvoska/rtsp-mixer/commit/890e824477065a3bbed4bc2863905c5c5d7c04ab))
* notification toggle not working — use strings for cross-isolate messaging ([67e0d7e](https://github.com/fvoska/rtsp-mixer/commit/67e0d7e934241543d278cd1249d908d3ac7822c3))
* prevent defunct widget state updates on monitoring screen dispose ([de2e570](https://github.com/fvoska/rtsp-mixer/commit/de2e570e12b1bf062b74f038019b6ec629ff259e))
* prevent duplicate camera loads and API rate limiting (429) ([c41f2ec](https://github.com/fvoska/rtsp-mixer/commit/c41f2ecf15f097a72e16465db5426373afd51467))
* remove broken notification pause button and all cross-isolate messaging ([f823458](https://github.com/fvoska/rtsp-mixer/commit/f823458cc71e886b5ff72640b8c01f58a15e8ade))
* request notification and battery optimization permissions on Android 13+ ([a0bf0e4](https://github.com/fvoska/rtsp-mixer/commit/a0bf0e41f76fde2e0ce68f0a2cfaaf843d46d09e))
* reuse cached RTSPS URLs to avoid API rate limiting on restart ([094b9b5](https://github.com/fvoska/rtsp-mixer/commit/094b9b5526966342fa9f9ce96a870d55c46519ee))
* revert to audio-pts based metering, remove broken bitrate/ebur128 approaches ([faf1018](https://github.com/fvoska/rtsp-mixer/commit/faf10183e663b88936da0392c72ad06fbd004f88))
* rewrite router redirect to properly resume monitoring on restart ([6c2f5e9](https://github.com/fvoska/rtsp-mixer/commit/6c2f5e9ee76ab5fa212049f6290919e9a523ebf0))
* serve cached cameras immediately, refresh from API in background ([a4b60b1](https://github.com/fvoska/rtsp-mixer/commit/a4b60b1b366bae49837efc5b77b0d04df001d7cd))
* show Resume button in notification when audio is paused ([20a0e56](https://github.com/fvoska/rtsp-mixer/commit/20a0e56772aac9e87e23d366f04f288271738668))
* start on login screen instead of flashing empty camera list ([6a144a8](https://github.com/fvoska/rtsp-mixer/commit/6a144a8284e611b42677c598f1c97d807231b5eb))
* **ui-spec:** resolve checker issues in phase 1 UI contract ([2f6d41d](https://github.com/fvoska/rtsp-mixer/commit/2f6d41d5e243ed40a3e759c3367b2040fbd3028b))
* video toggle no longer gets stuck in Connecting state ([e36cbfe](https://github.com/fvoska/rtsp-mixer/commit/e36cbfedb00b69505bc4bf56978ff251705b46a8))
* wait for RTSPS URLs before starting monitoring on resume ([2f50f45](https://github.com/fvoska/rtsp-mixer/commit/2f50f452c77ad55cc7eda5f19857da32c05ff6f2))
* **windows:** init local notifications, force plain RTSP, silence EGL spam ([118b03b](https://github.com/fvoska/rtsp-mixer/commit/118b03b6e485ffccafe0acc2704142ce581454cf))
* **windows:** silence experimental coroutine deprecation in MSVC ([c41838a](https://github.com/fvoska/rtsp-mixer/commit/c41838a8d8de15e6898357e22fb64888943c974e))


### Refactors

* **notifications:** migrate to flutter_local_notifications v21 API ([7189210](https://github.com/fvoska/rtsp-mixer/commit/718921033cb6a1b13b45c871221e5c6195733941))
* rename app to RTSP Mixer with tech.voska.rtsp_mixer application ID ([2f214c0](https://github.com/fvoska/rtsp-mixer/commit/2f214c0055057760a8c8b4bf6273d10deff5aaf2))
* rewrite Phase 1 with official Protect API and API key auth ([e1cff74](https://github.com/fvoska/rtsp-mixer/commit/e1cff74b2415b8fb8f1c715c553d24fb24fd16c4))


### Documentation

* **01-01:** complete project scaffold plan ([4a193e3](https://github.com/fvoska/rtsp-mixer/commit/4a193e3f635cd2cd80810297e9b594277f76b985))
* **01-02:** complete Protect API client & login screen plan ([87fa5cb](https://github.com/fvoska/rtsp-mixer/commit/87fa5cbe9833005b82cf6eee0b5ebb5502a298d2))
* **01-03:** add summary for state management and navigation plan (checkpoint pending) ([aed774a](https://github.com/fvoska/rtsp-mixer/commit/aed774a2c0e6a227cd5ace149d7ce72306d2c4bd))
* **01:** add phase 1 verification report (3/4 passed) ([34d6ef0](https://github.com/fvoska/rtsp-mixer/commit/34d6ef016323e036f3ca9eb5f37bef39f51c8dcd))
* **01:** capture phase context ([e45c2f8](https://github.com/fvoska/rtsp-mixer/commit/e45c2f84ab072c2ebf99f2948e351c0d35bfc26e))
* **01:** create phase plan ([ed4a43f](https://github.com/fvoska/rtsp-mixer/commit/ed4a43f0acd198390f5166da0bbda7dbf9116843))
* **01:** research phase domain ([b638195](https://github.com/fvoska/rtsp-mixer/commit/b638195f039079b5456fd71ad3dfb52c3fcc5ff8))
* **01:** UI design contract ([382f414](https://github.com/fvoska/rtsp-mixer/commit/382f414dfad854b20b363a166a2aa3bbd20ce3d4))
* **01:** UI design contract and state update ([34d3442](https://github.com/fvoska/rtsp-mixer/commit/34d3442f3ee5e4a0c63ed381eee3519c62f96b9e))
* **02-01:** complete media kit foundation plan ([23b0c0a](https://github.com/fvoska/rtsp-mixer/commit/23b0c0aea12b86b094ccb9d5475d3947d536ff0d))
* **02-02:** complete RTSP audio player and monitoring UI plan (checkpoint pending) ([63d1f03](https://github.com/fvoska/rtsp-mixer/commit/63d1f037b25c6d384761bbc4b40c4d0e13434873))
* **02:** create phase 2 plans for RTSP audio streaming ([7dfcf1d](https://github.com/fvoska/rtsp-mixer/commit/7dfcf1d80d9003b5f093ddd56ca36ac43328de18))
* **02:** record UI-SPEC approval in state ([3344277](https://github.com/fvoska/rtsp-mixer/commit/33442770df68486538928c40ff419eef066c52ba))
* **02:** research phase domain - RTSP audio streaming ([3bacba6](https://github.com/fvoska/rtsp-mixer/commit/3bacba610c1af2f272b5ea2ae11ea33beda57e5b))
* **02:** sync validation strategy with plan file paths ([31e1623](https://github.com/fvoska/rtsp-mixer/commit/31e16233df00d1c15787212ba53dd5aac654f5c1))
* **02:** UI design contract for RTSP audio streaming phase ([9060704](https://github.com/fvoska/rtsp-mixer/commit/90607048d0d48c31844efb88ace17e2236829ecd))
* **03-01:** complete Android foreground service infrastructure plan ([f0c30aa](https://github.com/fvoska/rtsp-mixer/commit/f0c30aa78d37f24eadda0ba20bbd8eabe6afbe64))
* **03-02:** complete foreground service lifecycle integration plan ([2078344](https://github.com/fvoska/rtsp-mixer/commit/2078344a4632f61bf725893a3897d6d41bae18a6))
* **03:** add phase verification report ([30336ef](https://github.com/fvoska/rtsp-mixer/commit/30336ef17a5b3f8b3ccee6e7d8239f9b1f204875))
* **03:** add validation strategy ([bae0ec2](https://github.com/fvoska/rtsp-mixer/commit/bae0ec2b8ed7c01b4c03d589c5d90d8e38f5e53b))
* **03:** capture phase context ([0bdf8a8](https://github.com/fvoska/rtsp-mixer/commit/0bdf8a84a267ba0816c6a5048a2e692347e0ff0d))
* **03:** create phase plan for Android background operation ([b7badc8](https://github.com/fvoska/rtsp-mixer/commit/b7badc88be7b0e0bcf3f7910108a5cea0f08f6dc))
* **03:** research Android background operation domain ([2dbb9fe](https://github.com/fvoska/rtsp-mixer/commit/2dbb9fe237f9a08d1dda26b1b3a9d0030337e555))
* **04-01:** complete reconnect-core plan ([f471646](https://github.com/fvoska/rtsp-mixer/commit/f47164695d70324b2db6baa7075e4f1c6e7252d4))
* **04-02,04-05:** add SUMMARY.md files completed inline ([6b60792](https://github.com/fvoska/rtsp-mixer/commit/6b607923800e4931c3d75340181953e9b85c9948))
* **04-03:** complete connection-status-ui plan ([0f71ed7](https://github.com/fvoska/rtsp-mixer/commit/0f71ed7eb25841f76b9d3aa91d4357bd86a47b0f))
* **04:** capture phase context ([e2fcff2](https://github.com/fvoska/rtsp-mixer/commit/e2fcff2047b6dd695e7a091a0442c082c1d3314b))
* **04:** research reliability + overnight monitoring phase ([9b62361](https://github.com/fvoska/rtsp-mixer/commit/9b623611bc710cfa43fe30a48a2fcbab48064cae))
* **04:** UI design contract for reliability + overnight monitoring ([6e717c8](https://github.com/fvoska/rtsp-mixer/commit/6e717c8ff91e555b34a78d96c9daed26a0a66406))
* **260516-vgb:** pre-dispatch plan for allow more than 2 cameras with performance warning ([4c24f63](https://github.com/fvoska/rtsp-mixer/commit/4c24f63fee155dc1b58129a425702690cc4b7c71))
* **260524-ffx:** pre-dispatch plan for Guard Android-only call sites for Windows desktop compatibility ([c9edbe7](https://github.com/fvoska/rtsp-mixer/commit/c9edbe7bfbf7e0c75bfe3da978360b0b2715d7f2))
* add STRM-03 stereo panning requirement to Phase 2 ([67973ee](https://github.com/fvoska/rtsp-mixer/commit/67973eec679c9fcf7f9ea079be12a3c044917604))
* complete project research ([c1c5ef7](https://github.com/fvoska/rtsp-mixer/commit/c1c5ef754cffa92d99742a51b6e049b0faa0c9f9))
* create roadmap (4 phases) ([9ef17fd](https://github.com/fvoska/rtsp-mixer/commit/9ef17fd2409ef2d528738a2d9f8283076d5fb69f))
* define v1 requirements ([4f1fc5f](https://github.com/fvoska/rtsp-mixer/commit/4f1fc5f16ba08c2debe564109cbf7c99daf2d97b))
* initialize project ([06520f8](https://github.com/fvoska/rtsp-mixer/commit/06520f8d865bb2c5c09eecde60f2bb9a85c56106))
* **notes:** capture overnight observations ([b03e86f](https://github.com/fvoska/rtsp-mixer/commit/b03e86f9fb26b75a4073d85c14742adeb1808591))
* **phase-03:** complete phase execution ([63dada0](https://github.com/fvoska/rtsp-mixer/commit/63dada09eb54d91a5eab48490451bc4e61b5dac1))
* **phase-04:** 04-04 SUMMARY + roadmap tick after wave 3 ([ef9ea5d](https://github.com/fvoska/rtsp-mixer/commit/ef9ea5db3827c20f9ba8c845b140d9de08561f01))
* **phase-04:** add validation strategy ([b955f7d](https://github.com/fvoska/rtsp-mixer/commit/b955f7d807c5bf1d58c7bc2925046a922c817f7a))
* **phase-04:** commit plans and tracking before execution ([7a6ed6b](https://github.com/fvoska/rtsp-mixer/commit/7a6ed6bd5719037fae5c7d0742461a8b75cbdf3d))
* **phase-04:** update tracking after wave 1 ([af7bb78](https://github.com/fvoska/rtsp-mixer/commit/af7bb78d4fe441a4323379530e88d1e0a962d519))
* **phase-04:** update tracking after wave 2 ([b70d9d0](https://github.com/fvoska/rtsp-mixer/commit/b70d9d04fc09c9d19c16a4267dbb08ea47c9b3b5))
* **phase-1:** add validation strategy ([39e3e48](https://github.com/fvoska/rtsp-mixer/commit/39e3e484921e2c8a549438e396170ccfaef46aff))
* **phase-2:** add validation strategy ([9808e9b](https://github.com/fvoska/rtsp-mixer/commit/9808e9bc9f80db8ebaafbcf17e3242ffc0fe5d9b))
* **planning:** record quick task 260514-siv (session history) ([1a6cc67](https://github.com/fvoska/rtsp-mixer/commit/1a6cc67f85789e746ddd56103cceb12710303720))
* **quick-260516-vgb:** allow more than 2 cameras with performance warning ([0807281](https://github.com/fvoska/rtsp-mixer/commit/0807281bc3d04ae76e66aa48616bda350902b882))
* **quick-260524-ffx:** Guard Android-only call sites for Windows desktop compatibility ([a3ef241](https://github.com/fvoska/rtsp-mixer/commit/a3ef241b06b9acd2a2086c90b29214d9dab3e937))
* **state:** record phase 1 context session ([4d6da2e](https://github.com/fvoska/rtsp-mixer/commit/4d6da2ef46ecdee2880723f9eb7155a34dd68e01))
* **state:** record phase 3 context session ([ed29765](https://github.com/fvoska/rtsp-mixer/commit/ed297658baebc42c72cef4683021c59cd215e790))
* **state:** record phase 4 context session ([d1dd2f2](https://github.com/fvoska/rtsp-mixer/commit/d1dd2f29a4feb5855139b52e109ac5ffb8663e32))
* **state:** record phase 4 UI-SPEC session ([c87f1b6](https://github.com/fvoska/rtsp-mixer/commit/c87f1b64b02be66875ff290d8bbec0bfdd81a7e5))
* **state:** update state for phase 3 execution start ([20ac648](https://github.com/fvoska/rtsp-mixer/commit/20ac648ea7a51dccc7dcfce01e379dc3ad5f8295))


### Chores

* **03-01:** add foreground service dependencies and configure Android platform ([9f2f4f6](https://github.com/fvoska/rtsp-mixer/commit/9f2f4f695c5626f0894a4024885fc4822b6bc656))
* add project config ([aaf801f](https://github.com/fvoska/rtsp-mixer/commit/aaf801f633b75853b046ffc1056d4c6844d38ddd))
* **android:** bump toolchain for flutter_local_notifications 21 ([c6aca87](https://github.com/fvoska/rtsp-mixer/commit/c6aca87d81c6aff3e8f967a66db4e174d4152378))
* **deps:** bump direct deps to latest compatible versions ([608204a](https://github.com/fvoska/rtsp-mixer/commit/608204a3d9f122275001782aa185b9a19a35c09d))
* **linux:** scaffold Linux desktop platform ([137e910](https://github.com/fvoska/rtsp-mixer/commit/137e910345770ac1a87ec34aa35e9ad7a8b793b5))
* **macos:** enable keychain entitlement and configure signing ([baf916f](https://github.com/fvoska/rtsp-mixer/commit/baf916fc934e23b1699a46700ab9cec5dd1d8d07))
* merge executor worktree (worktree-agent-a5b89d5d) ([261bee9](https://github.com/fvoska/rtsp-mixer/commit/261bee9559315889ab561a3982ca0447f1fd179d))
* merge executor worktree (worktree-agent-a72b0026) — plan 04-05 ([d981a75](https://github.com/fvoska/rtsp-mixer/commit/d981a7510bbdafac2e7d857407ec7887a8d16808))
* merge executor worktree (worktree-agent-aa03ab63) — plan 04-02 task 1 ([5f30009](https://github.com/fvoska/rtsp-mixer/commit/5f300099832aa17ecf04e40c0e08779ed1e4c3a9))
* stop tracking generated plugin registrants on macos/windows ([a835cd2](https://github.com/fvoska/rtsp-mixer/commit/a835cd2cae682e999751123120ed15cff78008da))
* **windows:** scaffold Windows desktop platform ([05e7cce](https://github.com/fvoska/rtsp-mixer/commit/05e7cce05cedde53af856eb2f64050408edfcbea))
