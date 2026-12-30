# What's New and Update Checks Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show once, skippable, what changed after an update, and look for new versions while the app stays open.

**Architecture:** A pure function turns the bundled `CHANGELOG.md` into a short list; a notifier compares the last version that ran with the running one, and the main shell pushes `/whats-new` over the opened app when there is something to say. The one-shot `updateCheckProvider` becomes `UpdateWatch`, a notifier with a timer that follows the app being on screen and feeds the existing strip and a row in About.

**Tech Stack:** Flutter 3.47.5, Riverpod 3, go_router, dio, package_info_plus. No new packages.

**Spec:** `docs/superpowers/specs/2026-12-30-whats-new-and-update-checks-design.md`

## Global Constraints

- Nothing here may throw into the app or touch a stream: catch, `appLog`, go on.
- Never in front of a session or microphone sharing that goes on by itself.
- No notification, no sound. No request to the network under `flutter test`.
- Pages use `LookPage`/`LookGroup`/`LookLink`; button styles are left alone.
- Conventional Commits. `flutter analyze` clean and the whole suite green before the last commit.

## Review Focus

- Signing out empties the storage: signing in again must not look like an update (Task 2).
- Start tapped while the changelog is still loading: no page over the running session (Task 2).
- An older or unreadable version (`0.0.0-dev`, a downgrade): no page, and the stored version stays (Task 2).
- Many skipped versions on a small phone with large text: Continue stays on screen (Task 3).
- The clock of the phone was set back: the check on return still happens (Task 4).

---

### Task 1: What is worth telling

**Files:**
- Create: `lib/features/about/news.dart`
- Test: `test/features/about/news_test.dart`

**Interfaces:**
- Consumes: `parseChangelog`, `parseInlineMarkdown`, `ChangelogRelease` (`changelog.dart`); `isNewerVersion` (`update_checker.dart`)
- Produces:
  - `enum NewsKind { changed('Works differently now'), added('New'), fixed('Fixed'), faster('Faster') }` with `final String title`
  - `class News { const News({required this.version, required this.items}); final String version; final Map<NewsKind, List<String>> items; }`, kinds in enum order, never an empty list
  - `String newsLine(String entry)`
  - `News? newsSince(List<ChangelogRelease> releases, {required String running, String? seen})`, null when there is nothing to tell

- [ ] **Step 1: Write the failing tests**

```dart
newsLine('**settings:** let it go up to 95% ([#73](https://x/73)) ([8f07272](https://x/c))') == 'Let it go up to 95%'
newsLine('fix it ([a1](https://x)), closes [#2](https://x/2)') == 'Fix it'
newsLine('see [the guide](https://x) for more') == 'See the guide for more'
```

`newsSince` on a changelog with 2.3.0 (feat C), 2.2.0 (feat B, fix F, chore), 2.1.0 (feat A, breaking X), 2.0.0 (chore only):
  - `seen: '2.1.0', running: '2.3.0'` → added `[C, B]`, fixed `[F]`, no other kinds, version `2.3.0`
  - `seen: '2.0.0', running: '2.2.0'` → no C; changed `[X]` is the first kind
  - `seen: null, running: '2.2.0'` → only what 2.2.0 brought
  - `seen: null, running: '2.0.0'` → null (chore only); `seen == running` → null; running absent from the changelog with `seen: null` → null

Real `CHANGELOG.md`, `seen: '0.0.0'`, running its newest version: at least 20 lines, none contains `](`, `http` or `**`.

- [ ] **Step 2: Run** `flutter test test/features/about/news_test.dart`. Expected: does not compile.
- [ ] **Step 3: Implement.** Kind by heading: contains `BREAKING` → changed, `Features` → added, `Bug Fixes` → fixed, `Performance` → faster, anything else left out. `newsLine` cuts the trailing references by regex, drops a leading bold run that ends in `:`, joins the text of the other runs, and raises the first letter.
- [ ] **Step 4: Run again.** Expected: PASS.
- [ ] **Step 5: Commit** `feat(about): pick from the changelog what an update brought`

### Task 2: Knowing that this start follows an update

**Files:**
- Create: `lib/features/about/providers/whats_new_provider.dart`
- Modify: `lib/features/onboarding/providers/setup_gate.dart` (`_decide`, `_onSignedOut`)
- Test: `test/features/about/whats_new_provider_test.dart`, `test/features/onboarding/setup_gate_test.dart`

**Interfaces:**
- Consumes: `newsSince`, `News`
- Produces:
  - `const kLastVersionKey = 'last_version'`
  - `final changelogSourceProvider = Provider<Future<String> Function()>` (the bundled asset)
  - `final whatsNewProvider = NotifierProvider<WhatsNew, News?>`
  - `Future<bool> WhatsNew.take()`: true at most once per process, with the news in `state`
  - `Future<void> WhatsNew.noteVersion()`: this version is the one that ran last

- [ ] **Step 1: Write the failing tests** (`SetupHarness` container, `PackageInfo.setMockInitialValues(version: '2.3.0')`, changelog overridden)
  - stored 2.1.0 → `take()` true, state holds 2.3.0, stored is now `2.3.0`; a second `take()` is false; a new container on the same storage: false
  - nothing stored → true, only 2.3.0's changes
  - stored 2.3.0 → false; an update with chores only → false and stored
  - stored 2.4.0, and running `0.0.0-dev` → false, stored value unchanged
  - `was_monitoring: 'true'` → false and stored stays 2.1.0; the same for `peer_host_config` with `autoResume: true`
  - a session begins while the changelog loads (a `Completer` as source, then `player.show([...])`) → false, stored stays 2.1.0
  - changelog throws → false, no exception
  - gate: a fresh install stores the version (`last_version == '2.3.0'`); a start asked only for the look does not (`null`); signing out and in again leaves `2.3.0`
- [ ] **Step 2: Run both files.** Expected: FAIL.
- [ ] **Step 3: Implement.** `take()` asks first whether something goes on: `AuthState.resumeMonitoring`, rooms in `audioPlayerProvider`, `peerHostProvider` `isRunning || isBusy`, or `autoResume` in `loadPeerHostConfig()`; asks again after loading, before writing. The version is stored when the page is handed out, or when there is nothing to tell. The gate calls `noteVersion()` unawaited when the decided phase is `open` without `onlyLook`, and in `_onSignedOut`.
- [ ] **Step 4: Run again.** Expected: PASS.
- [ ] **Step 5: Commit** `feat(about): notice the first start after an update`

### Task 3: The page

**Files:**
- Create: `lib/features/about/screens/whats_new_screen.dart`
- Modify: `lib/core/router/app_router.dart` (top-level `/whats-new`), `lib/core/widgets/main_shell.dart` (`initState`), `CLAUDE.md`
- Test: `test/features/about/whats_new_screen_test.dart`, `test/features/look/pages_test.dart`

**Interfaces:**
- Consumes: `whatsNewProvider`, `WhatsNew.take()`, `NewsKind.title`
- Produces: `class WhatsNewScreen extends ConsumerWidget`

- [ ] **Step 1: Write the failing tests** (`SetupHarness.open`, stored `onboarding_done: 'true'`, `last_version: '2.1.0'`)
  - the title `What's new in 2.3.0` stands, with `New` and `Fixed` above their lines; `Continue`, `Skip` and the system back each lead to `/monitoring`, and `reopen` does not show it again
  - `startPage` landing → Continue leads to `/landing`; startPage microphone → the page is over `/landing/microphone`
  - someone from 1.x (no `onboarding_done`) sees the look question first and this page after it
  - a session that resumes: the location is `/monitoring` and the page is absent
  - 40 lines at 320x480 with text scale 2: `Continue` is within the screen without scrolling
  - `pages_test.dart`: add `'what is new'` to `_pages` with news in all four kinds
- [ ] **Step 2: Run both files.** Expected: FAIL.
- [ ] **Step 3: Implement.** `LookPage.filled`: the groups scroll, and below them in a `SafeArea` stands an `OverflowBar` with a `FilledButton` `Continue` and a `TextButton` `Skip`, both `Navigator.maybePop`. A `LookGroup` per kind, a row per line. The shell calls `take()` once after its first frame and pushes when true and still mounted.
- [ ] **Step 4: Run again.** Expected: PASS.
- [ ] **Step 5: CLAUDE.md:** a section "After an update": where the words come from (so a PR title is read by parents), that the page never stands before something that resumes, and who writes `last_version`.
- [ ] **Step 6: Commit** `feat(about): show once what an update brought`

### Task 4: Checking while the app runs

**Files:**
- Create: `lib/core/services/update_watch.dart`
- Modify: `lib/core/services/update_checker.dart` (remove `updateCheckProvider`), `lib/core/widgets/update_banner.dart`, `CLAUDE.md`
- Test: `test/core/services/update_watch_test.dart`, `update_checker_test.dart`, `test/core/widgets/update_banner_test.dart`, `pages_test.dart` (new override)

**Interfaces:**
- Consumes: `UpdateChecker.fetchLatestRelease`, `selectUpdate`, `rememberDismissedUpdate`, `updateCheckDisabled`
- Produces:
  - `enum UpdateAnswer { newer, current, failed }`
  - `class UpdateStatus { const UpdateStatus({this.latest, this.currentVersion = '', this.dismissed}); AppUpdate? get newer; AppUpdate? get offered; }` (`offered` is `newer` unless dismissed, both through `selectUpdate`)
  - `class UpdateWatch extends Notifier<UpdateStatus>` with `Future<UpdateAnswer> check()` and `void dismiss()`
  - `final updateWatchProvider`, `final updateWatchEnabledProvider = Provider<bool>` (false under test), `final updateClockProvider = Provider<DateTime Function()>`

- [ ] **Step 1: Write the failing tests** (`testWidgets`, clock `tester.binding.clock.now`, a counting fake checker, container disposed in the test body)
  - one check at the start; none for 5 h 59 min, the second at 6 h
  - hidden at once: no check in 24 h; shown after 59 min: none; shown after 61 min: one
  - a failed check: the next after 15 min; back on screen after a failure 2 min ago: at once
  - clock set back a day while hidden: checked on return
  - found 2.7.0, then a failure: still offered; then 2.8.0: offered without a restart
  - 2.7.0 dismissed: `offered` null, `newer` still 2.7.0, storage has `2.7.0`; then 2.8.0: offered
  - dismissed in an earlier run: never offered, not for a frame
  - two `check()` at once: one request; `check()` works while the watch is disabled
  - disabled: no request
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** `AppLifecycleListener` `onHide` cancels the timer, `onShow` checks when due and plans the next; one `Timer` to the next due time (6 h, 15 min after a failure). On return due after 1 h, 1 min after a failure, or when the last check lies in the future. `fetchLatestRelease() == null` counts as failed and leaves the state. The dismissed version is read before the first state is set.
- [ ] **Step 4: Move the strip** to `ref.watch(updateWatchProvider).offered` and `dismiss()`; it needs no state of its own. Port its tests.
- [ ] **Step 5: Run** `flutter test test/core test/features/look`. Expected: PASS. Add two lines on the watch to the CLAUDE.md section.
- [ ] **Step 6: Commit** `feat(updates): look for new versions while the app is open`

### Task 5: Check by hand

**Files:**
- Modify: `lib/features/about/screens/about_screen.dart`
- Test: `test/features/about/update_row_test.dart`; `about_screen_links_test.dart` (needs a `ProviderScope`)

**Interfaces:**
- Consumes: `updateWatchProvider`, `UpdateWatch.check()`, `UpdateAnswer`, `openExternalLink`

- [ ] **Step 1: Write the failing tests** for the row `Check for updates`
  - at first `See if there is a newer version`; while it runs `Checking…` and a second tap does nothing
  - current: `This is the newest version`; failed: `Could not check. Is this phone online?`
  - newer, also when dismissed: `Roomtone 2.8.0 is available. Tap to download.`; the tap opens `downloadUrl` once and does not check
  - leaving the page during a check throws nothing
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement** as a private `ConsumerStatefulWidget` in a `LookGroup` of its own below the name plate.
- [ ] **Step 4: Run** `flutter analyze` and `flutter test`. Expected: no issues, all pass.
- [ ] **Step 5: Commit** `feat(about): check for updates by hand`, then push the branch.
