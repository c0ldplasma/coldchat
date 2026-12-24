# CLAUDE.md

ColdChat — a Flutter Twitch chat client, [c0ldplasma/coldchat](https://github.com/c0ldplasma/coldchat). The Dart package
is `coldchat`.
Ships as `com.plasmari.coldchat` (Apple team `RA25PYVUTF`), which is **not** the same app as upstream.

ColdChat supports **Android and iOS only**. Desktop and web support was removed; don't recreate the
`windows/`, `macos/`, `linux/` or `web/` folders.

`analysis_options.yaml` excludes `build/`, `android/` and `ios/`. Flutter itself adds an exclude for every
platform folder that exists before each command (`AnalysisOptionsMigration` in flutter_tools), so a stray
platform folder shows up as a change to this file.

This file holds the project rules; the install and release procedures are skills in `.claude/skills/`. Everything has been run and verified
on macOS with Xcode 26.5 / Flutter 3.47.8 (stable).

**Flutter 3.47.8 / Dart 3.13.7 is the minimum** (enforced in `pubspec.yaml`). Older SDKs are affected by
[GHSA-frr6-h895-5pxp](https://github.com/dart-lang/sdk/security/advisories/GHSA-frr6-h895-5pxp): `dart:io` on
Android trusts compromised eMudhra intermediate CAs, which allows TLS MitM of e.g. the Twitch token.

## Widgets only render state

Widgets (`lib/widgets/`, `lib/pages/`, `lib/components/`, `lib/sheets/`) render state and forward user actions,
nothing more. Requests, parsing, text transformations and decisions go into Cubits, repositories or plain functions in
`lib/data/`, `lib/tmi/` or `lib/tools/`, with unit tests there; the widget calls them and shows the result (texts from
`AppLocalizations` are picked in the widget, from a typed result). A widget never calls Helix, the `ApiClient` or
`package:http` itself: Helix lookups for the UI are in `lib/tmi/client/client_lookups.dart`, moderation in
`lib/tmi/moderation.dart`. `test/architecture_test.dart` enforces the network part in CI; the rest is up to review.

## One state-management style

There are two ways to hold state, and widgets use only these:

- **Runtime state** is a Cubit/Bloc in `lib/tmi/` or `lib/data/`, provided with `BlocProvider` (or owned by `Client`/
  `Channel` and passed with `bloc:`), rendered with `BlocBuilder`/`BlocSelector`/`BlocListener` and read with
  `context.read`. Cubits are never provided with plain `Provider`, which doesn't close them.
- **Saved settings** are the repositories' `changes` Listenables (`lib/data/repositories/box_changes.dart`), rendered
  with `ListenableBuilder`.

A widget never reaches another widget's `State` (`findAncestorStateOfType`, a `GlobalKey` to call its methods): put
what both need into a Cubit, like the composer's reply and mentions in `Channel.composerDraft`. Widgets don't
`listen` to a state stream and call `setState`; build from it with a `BlocBuilder` instead. Event streams that trigger
an action (an upload finished, a whisper to focus) are fine: subscribe in `initState`, cancel in `dispose`.
`test/architecture_test.dart` fails on `findAncestorStateOfType` and on a Cubit or Bloc in a plain `Provider`.

## Localization

`lib/l10n/app_localizations*.dart` is **generated and not tracked** (`.gitignore`). `generate: true` in
`pubspec.yaml` makes `flutter pub get`, `flutter run` and `flutter build` create them; after editing any
`lib/l10n/*.arb`, run this so the analyzer and tests see the change:

```bash
flutter gen-l10n
```

Add every new string to **all** `lib/l10n/*.arb` files, translated (`app_en.arb` is the template, see `l10n.yaml`);
there is no translation service, translations are written along with the change. `.gitattributes` marks the
arb files other than English and German `linguist-generated`, so GitHub collapses them in PR diffs. CI fails if a language
lacks a key (gen-l10n lists those in `build/untranslated_messages.json`). Use `AppLocalizations.of(context).key` (no `!`: `nullable-getter: false` in `l10n.yaml`), and
don't put user-facing text in Dart string literals: `test/architecture_test.dart` fails on a word in a literal given to
`Text(`, a tooltip, title, label or hint in the UI folders (end the line with `// Not translated: <why>` for a
deliberate exception, like a license's name). gen-l10n only checks that every language has every key, so text typed
into the code would stay English everywhere. Times of day go through `clockTimeOf` (`lib/tools/clock_time.dart`),
which follows the language (12-hour in English, 24-hour in German) and the phone's 24-hour setting.

## CI and tooling

`.github/workflows/build.yml` runs on pushes to `main` and on PRs: `flutter analyze`, `flutter test`, a formatting check and the localization check,
and an Android and an unsigned iOS build. It pins the Flutter version; raise `FLUTTER_VERSION` there together with
the minimum in `pubspec.yaml`. Lints are `flutter_lints` plus stricter settings in
`analysis_options.yaml` (keep `flutter analyze` at "No issues found!"; `dart fix --apply` fixes the mechanical ones):
strict casts and inference, so JSON values need an explicit `as` and untyped calls like `showModalBottomSheet`
need a type argument; every future is awaited or wrapped in `unawaited(...)`; imports inside `lib/` are relative. Unit tests live in `test/` (`flutter test`; on a fresh checkout run `flutter pub get` and `dart run build_runner build` first).
`test/data/hive_storage_test.dart` opens `test/fixtures/hive_models.hive`, a box written by an earlier version: if it
fails, a typeId or field number changed, so revert that rather than regenerating the fixture. Code is formatted with `dart format` at width 120 with trailing commas preserved (settings in
`analysis_options.yaml`): run `dart format lib` before committing. The commit that formatted everything is listed in
`.git-blame-ignore-revs`, which GitHub's blame skips; locally run `git config blame.ignoreRevsFile .git-blame-ignore-revs`
once. Dependabot (`.github/dependabot.yml`) opens monthly PRs for actions and pub
packages: minor and patch updates grouped, each major update on its own.

**Every change to logic comes with tests** in the same PR: new or changed parsing, state handling, decisions (who
may do what, when to retry, what to send), and every bug fix (add a test that fails without the fix). When code
is hard to test, make it testable instead of skipping the test: move the decision into a small pure function
(like `lib/tools/account_swipe.dart`), or pass in what it depends on (an `http.Client`, a socket factory like
`Connection(openSocket:)`, a clock, a byte reader like `UploadQueueCubit(readBytes:)`). Widget tests are welcome
for UI behavior that broke before. Pure layout and styling changes
don't need tests. If a test really isn't practical, say why in the PR description.

## Pull requests

Work on a branch and open a PR against `main`; `main` is protected. PRs are **squash-merged** and need the required
checks **Analyze, Android and iOS** to pass, but don't have to be up to date with `main`; head branches are deleted
after merging. The owner merges and turns on auto-merge, not the AI. Give PRs a descriptive title:
`gh release create --generate-notes` builds the changelog from them.

## Versioning

`pubspec.yaml`'s `version: <name>+<build>` on `main` is always the **last release**. Flutter maps it to
`CFBundleShortVersionString`/`CFBundleVersion` on iOS and `versionName`/`versionCode` on Android.

- **Version name** is semver, `MAJOR.MINOR.PATCH`. Bump MINOR for a release with new features, PATCH for
  a fix-only release, MAJOR only for big breaks. Never go below an already uploaded version: App Store
  Connect rejects a version lower than an approved one.
- **Build number** is one global counter shared by iOS and Android. It only ever goes up and is **never**
  reset when the version name changes. Every upload needs a number no earlier upload has used.
- 2.0.0 builds up to +119 went to TestFlight and local test installs went up to +123, so ColdChat's own
  versioning starts at **2.1.0+124**.

A release is one commit on `main` that sets the new version, followed by a tag, a GitHub release and the store
uploads. The **`release` skill** (`.claude/skills/release/`) has the exact steps.

**Test builds never edit `pubspec.yaml`.** To tell a local install apart, pass the number at build time
instead, e.g. `flutter build ios --release --build-number=126`. Use a number above the last release, and
remember the next real release then has to go above it too.

The app shows its version and build at the bottom of Settings (`package_info_plus`), which makes it easy
to see which build a bug report is about.

## Analyze and build warnings

`flutter analyze` is **clean** — keep it at "No issues found!". `flutter build apk` and `flutter build ios`
also run without warnings; treat any new one as something to fix, not as noise.

All colors come from `lib/theme/coldchat_theme.dart`. Backgrounds are always Indigo's palette; the user's accent
color (Settings → Accent color; default Ice, the blue of the app icon) only changes `colorScheme.primary` and its
containers, and OLED black (Settings →
Appearance) makes the dark chat background pure black. Colors ColorScheme has no role for (the glass of the floating
controls, sheets, raised pills, links, chatter name readability) are in the `ChatColors` theme extension: use
`ChatColors.of(context)` instead of picking scheme colors or checking the brightness in a widget. Don't wrap widgets
in a `Theme(...)` to recolor them: a bottom sheet opened below one keeps a frozen copy of it and stops following
light/dark switches. Pass colors with `DefaultTextStyle`/`IconTheme` instead, like `Surface` does.
Colors with a fixed meaning in every accent and mode (the live dot, the unread badge, ban/unban, Twitch purple) are
static constants on `ChatColors`. `test/architecture_test.dart` fails on a `Color(0x…)` or a named `Colors.*` outside
`lib/theme/`; only black, white and transparent are allowed there (scrims and text over stream thumbnails).

Controls that float over moving content (the composer, the channel switcher, the chat's and home tab's top pills, the
emote panel's section bar) are `Glass` (`lib/components/glass.dart`): blurred and tinted with `ChatColors.glass`. Fade
one with its `strength`, not an `Opacity`, which doesn't fade the blur. The content scrolls on under them, with an
`EdgeFade` (`lib/components/edge_fade.dart`) at the screen's edges instead of an opaque bar; nothing covers the status
bar. Round buttons use `Pressable` (shrinks when pressed, no ripple). The emote panel isn't part of the chat view: the
home page shows it in the keyboard's place (`EmotePanelHost`, state in `EmotePanelCubit`), as tall as the keyboard
(learned and saved in `SettingsRepository.keyboardHeight`), and emotes go to the composer through
`ComposerDraft.insert`.

Gotcha: `ConnectionState` collides with Flutter's own `ConnectionState` from `package:flutter/material.dart`.
In any widget file, import the TMI one with a prefix:

```dart
import '../tmi/connection/connection_state.dart' as tmi;
```

## Installing on a device

**Never use `flutter install`.** It uninstalls the app first and takes all Hive boxes with it (accounts, channels,
settings, emote cache, seen mentions). Install in place instead: `devicectl` on iOS, `adb install -r` on Android. The
**`install-on-devices` skill** (`.claude/skills/install-on-devices/`) has the steps. Data survives only while the
bundle ID and signing key stay the same; otherwise the install is refused and only delete + install (losing the data)
helps.

## iOS

The deployment target is iOS 15.0, which App Store Connect requires from Spring 2027. The app is iPhone-only
(`TARGETED_DEVICE_FAMILY = 1`), so the store needs no iPad screenshots. It runs in portrait only: landscape isn't laid out
well yet, so `Info.plist` lists only `UIInterfaceOrientationPortrait` and Android's `MainActivity` has
`android:screenOrientation="portrait"` (which Android 16 ignores on tablets and foldables, where the app may still
rotate). Signing is automatic with team `RA25PYVUTF`;
`ios/ExportOptions.plist` exports for App Store Connect.

The Twitch logins (`TwitchAccounts` box) are kept out of backups on both platforms: on Android by the rules in
`android/app/src/main/res/xml/`, on iOS by storing the box in `Documents/Logins`, which `AppDelegate.swift` excludes
from backups at every launch (`AccountRepository.iosLoginsFolder`; older installs are moved there at startup).

`ios/Runner/PrivacyInfo.xcprivacy` is the app's privacy manifest: no tracking, no collected data, no
required-reason APIs (plugins and the Flutter engine ship their own). Update it if the app ever starts using
one, e.g. `UserDefaults` or file timestamps.

## Android signing

Release builds are signed with the **Play upload key** when `android/key.properties` exists; otherwise
`android/app/build.gradle.kts` falls back to the debug key, so CI and fresh clones still build (but those
builds can't go to Play).

- Keystore: `~/.android/coldchat-upload.jks`, alias `upload`. Its password is in the keychain as
  `COLDCHAT_UPLOAD_KEYSTORE`; never print it. Neither file is in the repo; `android/.gitignore` excludes
  `key.properties`, `*.jks` and `*.keystore`. **Back up the keystore.** With Play App Signing a lost upload key can be
  reset through Play support, but that takes days.
- `android/key.properties` (local only): `storePassword` and `keyPassword` (both the keystore password), `keyAlias=upload`,
  `storeFile=/Users/<you>/.android/coldchat-upload.jks`.
- The Play Store delivers builds signed with Google's app signing key, not the upload key. A locally built release
  can't update a Play install (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`) and vice versa: uninstall first, losing the data.

## App icon

`assets/icon.png` is the square, full-bleed 1024px source; iOS and Android launchers round the corners
themselves. After changing it, run `dart run flutter_launcher_icons` and commit the generated files in
`android/` and `ios/`. Android 8+ uses an adaptive icon (`adaptive_icon_*` in `pubspec.yaml`).

## Repo gotchas

- `origin` is `c0ldplasma/coldchat` (push here, open PRs against its `main`). It is public — keep Apple IDs,
  device UDIDs, passwords and API keys out of committed files.
- Every HTTP request goes through the one `ApiClient` (`lib/api/api_client.dart`, created in `main.dart`): shared
  connections, a default timeout, `ApiException` for non-2xx. Each service is a thin class on top of it (`HelixApi`,
  `TwitchAuthApi`, `SevenTvApi`, …); `Client` holds `helix` and `twitchAuth`, `HelixApi.forToken` sends as a specific
  account. Don't call `http.get` & co. directly. Tests inject a `MockClient` via `test/api/fake_api.dart`.
- ColdChat talks only to Twitch and the emote/badge/upload services it names in `lib/api/`. User cards and the
  channel header come from Helix (`Twitch.profile`, needs a login); the chatter list and `@` autocomplete use
  `Channel.recentChatters`, the people who wrote in the loaded chat, because Twitch only gives the full viewer
  list to the channel's moderators.
- `*.g.dart` files (json_serializable, Hive adapters) are **generated and not tracked**. After a fresh checkout or
  after changing an annotated model, run `dart run build_runner build --delete-conflicting-outputs`.
- Storage is **`hive_ce`**, the maintained continuation of hive 2 (which stopped at 2.2.3); it reads boxes written by
  hive 2 unchanged. Never change a `@HiveType` typeId or a `@HiveField` number of a stored model, or existing data
  stops loading: add new fields with new numbers and a `defaultValue`. `main.dart` registers the adapters with
  `Hive.registerAdapters()` from the generated `lib/hive_registrar.g.dart`, which lists every `@HiveType`; never
  register one by hand (`test/architecture_test.dart` checks). All box access goes through the typed
  repositories in `lib/data/repositories/` (opened together by `Repositories.open()` in `main.dart`, provided to
  widgets with `context.read<...Repository>()`, passed to `Client` in its constructor): don't call `Hive.box` or
  `box.listenable()` anywhere else, and keep box names and keys as constants on the repository that owns them.
- Twitch login uses ColdChat's own **public** Twitch app (`twitchClientId` in `lib/api/twitch/twitch_oauth.dart`) in the
  system's login sheet (ASWebAuthenticationSession / Android Custom Tab, via `flutter_web_auth_2`), not a web
  view. Twitch only redirects to web addresses, so the redirect is `docs/auth.html` on GitHub Pages
  (`https://c0ldplasma.github.io/coldchat/auth.html`, registered exactly like that in the dev.twitch.tv console),
  which forwards the answer to `coldchat://auth`. Android receives that in flutter_web_auth_2's
  `CallbackActivity` (`AndroidManifest.xml`). The relay must be live on GitHub Pages before a login can work.
  Long-pressing "Log in with Twitch" opens the access-token input instead (used by app review).
- The iOS project uses **Swift Package Manager only**; CocoaPods was removed (no `Podfile`). Don't run
  `pod install`. `android/` and `ios/` are tracked, because the AGPL requires publishing everything needed to build
  the shipped app. Their own `.gitignore` files keep generated files and signing keys out; never commit a keystore,
  `key.properties` or anything with an Apple ID in it.
- The app font is **Google Sans Flex** (OFL, `fonts/OFL.txt`), a variable font. `ColdChatTheme.fontVariations` narrows it
  to look like the Product Sans used before. Don't add a `wght` variation there: it overrides `FontWeight`, and bold
  text stops being bold. Product Sans itself is proprietary and must not be bundled.
- `docs/` is the website on GitHub Pages (`https://c0ldplasma.github.io/coldchat/`): the support page, the
  **privacy policy** and the terms, linked from the account sheet, Settings → About and the store listings. The
  privacy policy lists every host the app contacts and what it sends. **When adding, removing or changing a
  network service (`lib/api/`, upload hosts, image sources), update `docs/privacy.html` in the same PR** and bump
  its date; the App Store privacy label and Play data safety form must match it.
- Settings → About shows the AGPL notices and links the source of the installed build by its release tag.
- Emote and badge images use `EmoteCacheManager.instance` (`lib/data/emote_cache.dart`): limited to 500 MB, least
  recently used evicted first, 90-day stale period. Pass it as `cacheManager:` to every `CachedNetworkImage` of an
  emote or badge (`test/architecture_test.dart` checks this); avatars, thumbnails and embeds use the default cache.
  Don't override the servers' `max-age`: Twitch and FFZ can change an image under the same URL.
- `build/` is currently untracked but present in the working tree; don't commit it.
- **Mentions in the bell** (`NotificationsCubit`, stored in the `Mentions` box): unread until seen, which means on screen
  in their chat (`MentionsSeenTracker`) or in the opened list. Reading one doesn't remove it: they leave after 7 days,
  over 200 entries or with Clear all. The `SeenMentions` box only remembers which ids were already added.
- **Whispers** (`lib/tmi/whispers/`) arrive over EventSub WebSocket (`lib/api/twitch/eventsub_socket.dart`,
  `user.whisper.message`) and are sent with Helix `POST /whispers`; IRC whispers are not used. Both need the
  `user:manage:whispers` scope, which logins from before 2.3.0 lack (they have to sign in again). Twitch has no
  whisper history API, so conversations are stored on the device in the `Whispers` Hive box as IRC-shaped lines,
  and each conversation is a `WhisperChannel` (a `Channel` that is never joined) so the chat view and composer
  work unchanged. `/w <user> [message]` is handled in `ChannelView.sendMessage`.
- Twitch login uses the OAuth **implicit grant** (`response_type=token` in `lib/api/twitch/twitch_oauth.dart`),
  so there is no refresh token and an expired login can only be fixed by signing in again. See
  `lib/widgets/login_expired_banner.dart` and `AccountSession.validateCredentials` (`lib/tmi/client/account_session.dart`).
