# Changelog

## 0.1.1

- The SDK's React Native runtime is freed once the conference is closed (`destroyReactNative()`, as in the Jitsi Meet
  SDK samples), instead of staying in memory until the app is killed. Skipped when another conference opened
  meanwhile; the next `join` recreates it.

## 0.1.0

First version, extracted from the Chessio app.

- `join`, `leave`, `expand`; `conferenceJoined`, `conferenceTerminated`, `readyToClose` events.
- Join options: JWT, subject, language, user info, initial mute, Picture-in-Picture, feature flags, config overrides.
- iOS: system Picture-in-Picture built by the plugin (`JitsiSystemPip`), video kept in the background
  (`JitsiAppStateGuard`), optional iPhone portrait lock (`lockPortraitOnPhone`).
- Jitsi Meet SDK 13.3.4 (iOS, CocoaPods and Swift Package Manager), 13.3.3 (Android). With Swift Package Manager,
  WebRTC (155.0.1) and Giphy (2.2.16) are pinned to the versions the SDK binary was built with.
