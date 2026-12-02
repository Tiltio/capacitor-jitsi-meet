# @tiltio/capacitor-jitsi-meet

Capacitor plugin that opens a [Jitsi Meet](https://jitsi.org/) conference in a **native full-screen view**, with the
official Jitsi Meet mobile SDK. It replaces the Jitsi IFrame API inside the WebView, which on mobile shows the desktop
layout and can't go full screen or into Picture-in-Picture.

| Feature                          | iOS                                     | Android                    |
| -------------------------------- | --------------------------------------- | -------------------------- |
| Native full-screen conference    | ✅ view over the WebView                | ✅ `JitsiMeetActivity`     |
| System Picture-in-Picture        | ✅ built by the plugin (see below)      | ✅ provided by the SDK     |
| PiP when leaving the app         | ✅ automatic                            | ✅ automatic               |
| PiP from the call's PiP button   | ✅                                      | ✅                         |
| Landscape only during the call   | ✅ opt-in (`lockPortraitOnPhone`)       | ✅ (call activity rotates) |
| Audio in background              | ✅ (`audio` background mode)            | ✅                         |
| JWT, feature flags, config       | ✅                                      | ✅                         |
| Web                              | ❌ use the Jitsi IFrame API             | ❌                         |

Jitsi Meet SDK **13.3.4** on iOS, **13.3.3** on Android. Capacitor **9**.

## Requirements

| Plugin version | Capacitor version |
| -------------- | ----------------- |
| 1.x            | 9                 |
| 0.x            | 8                 |

With Capacitor 8, install the 0.x line: `npm install @tiltio/capacitor-jitsi-meet@^0`.

- Capacitor 9 (Node 24+, Xcode 27+).
- iOS **16.0+** (Capacitor 9 minimum), CocoaPods or Swift Package Manager.
- Android **API 26+** (SDK minimum), Java 21.
- A Jitsi Meet deployment (self-hosted, or JaaS / 8x8.vc). `meet.jit.si` ends embedded meetings after 5 minutes: fine
  for testing, not for production.

## Install

```bash
npm install @tiltio/capacitor-jitsi-meet
npx cap sync
```

### iOS

1. **Deployment target**: iOS 16.0 (Capacitor 9 default). With CocoaPods, in `ios/App/Podfile`: `platform :ios, '16.0'`.

   With Swift Package Manager, the plugin pins the SDK's Giphy dependency to **2.2.16**: the SDK declares
   `from: "2.2.16"`, but its binary fails to load with a newer Giphy (`Symbol not found: …GiphyUISDK…`). Don't
   require another Giphy version in your app.

2. **Info.plist**:

   ```xml
   <!-- Required by the SDK, even if users join muted. -->
   <key>NSCameraUsageDescription</key>
   <string>Used to show your video during calls.</string>
   <key>NSMicrophoneUsageDescription</key>
   <string>Used to let you speak during calls.</string>
   <!-- Required by App Store Connect (ITMS-90683): the SDK links EventKit (react-native-calendar-events). -->
   <key>NSCalendarsUsageDescription</key>
   <string>The app doesn't use your calendar.</string>
   <key>NSCalendarsFullAccessUsageDescription</key>
   <string>The app doesn't use your calendar.</string>
   <!-- The call keeps running, and PiP keeps updating, in the background. -->
   <key>UIBackgroundModes</key>
   <array>
       <string>audio</string>
   </array>
   ```

   The calendar keys aren't in the Jitsi documentation, but App Store Connect rejects builds without them: the SDK
   binary links `EventKit.framework`. Calendar access is never requested if you keep the `calendar.enabled` feature
   flag off (recommended, see [Recommended flags](#recommended-flags)). Write the purpose string in your own words and
   languages.

3. **Landscape only during the call (optional)**: to keep the app in portrait on iPhone and allow landscape only while
   the conference is full screen, allow landscape in `Info.plist` and set `lockPortraitOnPhone`:

   ```xml
   <key>UISupportedInterfaceOrientations</key>
   <array>
       <string>UIInterfaceOrientationPortrait</string>
       <string>UIInterfaceOrientationLandscapeLeft</string>
       <string>UIInterfaceOrientationLandscapeRight</string>
   </array>
   ```

   ```json
   { "plugins": { "JitsiMeet": { "lockPortraitOnPhone": true } } }
   ```

   Without it, the plugin doesn't touch orientations: the conference follows your app's settings.

### Android

1. **Maven repositories**: the Jitsi SDK and its React Native / WebRTC dependencies aren't on Maven Central. Add them
   to `android/build.gradle`:

   ```groovy
   allprojects {
       repositories {
           google()
           mavenCentral()
           maven { url = "https://github.com/jitsi/jitsi-maven-repository/raw/master/releases" }
           maven { url = "https://www.jitpack.io" }
       }
   }
   ```

2. **minSdk 26**: Capacitor 9 default. Check `android/variables.gradle` has `minSdkVersion = 26` or more.

3. **Permissions and activity**: nothing to add. `CAMERA`, `RECORD_AUDIO`, `JitsiMeetActivity`
   (`supportsPictureInPicture="true"`) and the SDK's services come from the SDK's manifest.

4. **Release builds (R8)**: the plugin ships keep rules for the SDK (`consumerProguardFiles`). Test a minified release
   build before publishing your app.

## Usage

```ts
import { JitsiMeet } from '@tiltio/capacitor-jitsi-meet';

await JitsiMeet.addListener('conferenceJoined', () => console.log('joined'));
await JitsiMeet.addListener('conferenceTerminated', ({ error }) => {
  if (error) console.warn('conference ended on error', error);
});
await JitsiMeet.addListener('readyToClose', () => console.log('closed'));

await JitsiMeet.join({
  serverURL: 'https://meet.example.com',
  room: 'my-room',
  token: jwt,
  lang: 'en',
  userInfo: { displayName: 'Ada Lovelace' },
  audioMuted: true,
  videoMuted: true,
  featureFlags: {
    'prejoinpage.enabled': false,
    'welcomepage.enabled': false,
    'calendar.enabled': false,
  },
  configOverrides: { disableDeepLinking: true },
});

// Back from PiP, or after the user left the call screen:
await JitsiMeet.expand();

// When the user leaves the screen:
await JitsiMeet.leave();
```

### Recommended flags

The plugin sets no feature flag itself, except `pip.enabled` (from `pictureInPicture`). Flag names are in
[`react/features/base/flags/constants.ts`](https://github.com/jitsi/jitsi-meet/blob/master/react/features/base/flags/constants.ts).
For an app that manages access to the meeting itself:

| Flag                                                                         | Value   | Why                                       |
| ---------------------------------------------------------------------------- | ------- | ----------------------------------------- |
| `prejoinpage.enabled`, `welcomepage.enabled`, `server-url-change.enabled`    | `false` | The app opens the room directly           |
| `invite.enabled`, `add-people.enabled`                                       | `false` | Invitations go through the app            |
| `meeting-password.enabled`, `security-options.enabled`, `lobby-mode.enabled` | `false` | Access goes through the app (JWT)         |
| `call-integration.enabled`                                                   | `false` | No CallKit / ConnectionService            |
| `calendar.enabled`                                                           | `false` | Never asks for calendar access            |
| config `disableDeepLinking`                                                  | `true`  | No "open in the Jitsi app" screen         |

### Errors

Useful `conferenceTerminated` `error` values (lib-jitsi-meet): `conference.destroyed` (a moderator ended the meeting
for everyone), `conference.connectionError.notAllowed` / `connection.passwordRequired` (token refused or expired),
connection errors (`connection.droppedError`…). A kick-out ends the conference with an error containing `kick`: no
dedicated SDK event, check it against your deployment.

## How it works

### iOS

- The conference is a `JitsiMeetView` added full screen over the Capacitor WebView. While it's visible, the status bar
  is hidden (and, with `lockPortraitOnPhone`, landscape is allowed on iPhone).
- **Picture-in-Picture.** The Jitsi Meet SDK doesn't implement system PiP on iOS (it only asks the host app through
  `enterPictureInPicture`). `JitsiSystemPip` builds it with Apple's public API:
  - it finds the largest video view of the call (`RTCVideoView`, from the react-native-webrtc bundled in the SDK) and
    subscribes to its `videoTrack` as an extra `RTCVideoRenderer`;
  - frames (hardware `CVPixelBuffer`, or I420 converted to NV12) go into an `AVSampleBufferDisplayLayer` hosted by an
    `AVPictureInPictureVideoCallViewController`;
  - an `AVPictureInPictureController` starts it from the call's PiP button, or automatically when the app goes to the
    background. Started from the app, the full-screen call hides and the app is usable under the PiP window; restoring
    from the window brings the call back full screen.
  - Out of PiP, one frame per second is rendered (what the system shows when PiP starts); in PiP, every frame, except
    those arriving while the previous one is still being processed.
- **Video in the background.** In the background, Jitsi's React Native UI stops receiving video (`lastN` set to 0), so
  the PiP window would freeze. `JitsiAppStateGuard` intercepts `-[RCTAppState handleAppStateDidChange:]` and, during a
  call with PiP, ignores the "will resign active" and "did enter background" notifications. Returning to the
  foreground is passed through.
- **Memory.** Once the conference view is removed, the plugin frees the SDK's React Native runtime
  (`destroyReactNative()`, as in the SDK samples), unless another conference opened meanwhile. The next `join`
  recreates it.

### Android

- The conference runs in the SDK's `JitsiMeetActivity` (`singleTask`, `supportsPictureInPicture`). Leaving the app
  during the call enters system PiP (SDK behaviour).
- Events come from the SDK's local broadcasts (`BroadcastEvent`). `leave()` sends the SDK's hang-up broadcast and waits
  for `READY_TO_CLOSE` (3 s max), so a conference opened right after isn't closed by the previous one.
- `expand()` brings `JitsiMeetActivity` back to the front if a call is in progress.
- **Memory.** Once `JitsiMeetActivity` is destroyed (not on a configuration change), the plugin frees the SDK's React
  Native runtime (`JitsiMeet.destroyReactNative()`, as in the SDK samples), unless another conference opened
  meanwhile. The next `join` recreates it.

## Limitations

- **iOS internals.** `JitsiSystemPip` relies on the `RTCVideoView` class and its `videoTrack` property
  (react-native-webrtc), and `JitsiAppStateGuard` on `RCTAppState` (React Native), both bundled in the SDK. They aren't
  public SDK API: re-test PiP after every SDK upgrade. If they change, nothing crashes: the PiP window stays black or
  freezes in the background.
- **Bandwidth.** During a call with PiP, Jitsi keeps receiving video in the background, even if the user closed the
  PiP window.
- **App size.** The SDK bundles React Native and WebRTC: expect tens of MB more.
- **Android** hasn't been tested on a device yet (it builds; PiP, rotation and events are the SDK's documented
  behaviour).
- **Option types on Android**: feature flags and config overrides accept booleans, integers and strings (and string
  arrays for config overrides). Other values are ignored with a warning in Logcat.
- No web implementation: use the [IFrame API](https://jitsi.github.io/handbook/docs/dev-guide/dev-guide-iframe).

## Configuration

<docgen-config>
<!--Update the source file JSDoc comments and rerun docgen to update the docs below-->

Read once, when the app starts.

| Prop                      | Type                 | Description                                                                                                                                                                                                                       | Default            | Since |
| ------------------------- | -------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------ | ----- |
| **`lockPortraitOnPhone`** | <code>boolean</code> | iPhone only: keep the app in portrait, and allow landscape only while a conference is full screen. Landscape must be allowed in the app's `Info.plist` (`UISupportedInterfaceOrientations`). iPad orientations are never changed. | <code>false</code> | 0.1.0 |

### Examples

In `capacitor.config.json`:

```json
{
  "plugins": {
    "JitsiMeet": {
      "lockPortraitOnPhone": true
    }
  }
}
```

In `capacitor.config.ts`:

```ts
/// <reference types="@tiltio/capacitor-jitsi-meet" />

import { CapacitorConfig } from '@capacitor/cli';

const config: CapacitorConfig = {
  plugins: {
    JitsiMeet: {
      lockPortraitOnPhone: true,
    },
  },
};

export default config;
```

</docgen-config>

## API

<docgen-index>

* [`join(...)`](#join)
* [`leave()`](#leave)
* [`expand()`](#expand)
* [`addListener('conferenceJoined', ...)`](#addlistenerconferencejoined-)
* [`addListener('conferenceTerminated', ...)`](#addlistenerconferenceterminated-)
* [`addListener('readyToClose', ...)`](#addlistenerreadytoclose-)
* [`removeAllListeners()`](#removealllisteners)
* [Interfaces](#interfaces)
* [Type Aliases](#type-aliases)

</docgen-index>

<docgen-api>
<!--Update the source file JSDoc comments and rerun docgen to update the docs below-->

### join(...)

```typescript
join(options: JitsiMeetJoinOptions) => Promise<void>
```

Opens the conference full screen, over the app. Replaces a conference already open.

Resolves once the call screen is shown, not when the room is joined (see `conferenceJoined`).

Not available on the web: use the Jitsi IFrame API.

| Param         | Type                                                                  |
| ------------- | --------------------------------------------------------------------- |
| **`options`** | <code><a href="#jitsimeetjoinoptions">JitsiMeetJoinOptions</a></code> |

**Since:** 0.1.0

--------------------


### leave()

```typescript
leave() => Promise<void>
```

Hangs up and closes the conference.

On Android, resolves once the call screen is closed (3 s max). On iOS, no event is emitted for a conference
closed by `leave()`.

**Since:** 0.1.0

--------------------


### expand()

```typescript
expand() => Promise<void>
```

Brings the conference back full screen: out of Picture-in-Picture, or after the user left the call screen.
Does nothing without a conference.

**Since:** 0.1.0

--------------------


### addListener('conferenceJoined', ...)

```typescript
addListener(eventName: 'conferenceJoined', listenerFunc: () => void) => Promise<PluginListenerHandle>
```

The local participant joined the room.

| Param              | Type                            |
| ------------------ | ------------------------------- |
| **`eventName`**    | <code>'conferenceJoined'</code> |
| **`listenerFunc`** | <code>() =&gt; void</code>      |

**Returns:** <code>Promise&lt;<a href="#pluginlistenerhandle">PluginListenerHandle</a>&gt;</code>

**Since:** 0.1.0

--------------------


### addListener('conferenceTerminated', ...)

```typescript
addListener(eventName: 'conferenceTerminated', listenerFunc: (event: ConferenceTerminatedEvent) => void) => Promise<PluginListenerHandle>
```

The conference ended. `error` is set when it ended on an error.

| Param              | Type                                                                                                |
| ------------------ | --------------------------------------------------------------------------------------------------- |
| **`eventName`**    | <code>'conferenceTerminated'</code>                                                                 |
| **`listenerFunc`** | <code>(event: <a href="#conferenceterminatedevent">ConferenceTerminatedEvent</a>) =&gt; void</code> |

**Returns:** <code>Promise&lt;<a href="#pluginlistenerhandle">PluginListenerHandle</a>&gt;</code>

**Since:** 0.1.0

--------------------


### addListener('readyToClose', ...)

```typescript
addListener(eventName: 'readyToClose', listenerFunc: () => void) => Promise<PluginListenerHandle>
```

The call screen is closed (hang up, conference ended, error). Always the last event of a conference.

| Param              | Type                        |
| ------------------ | --------------------------- |
| **`eventName`**    | <code>'readyToClose'</code> |
| **`listenerFunc`** | <code>() =&gt; void</code>  |

**Returns:** <code>Promise&lt;<a href="#pluginlistenerhandle">PluginListenerHandle</a>&gt;</code>

**Since:** 0.1.0

--------------------


### removeAllListeners()

```typescript
removeAllListeners() => Promise<void>
```

Removes all listeners for this plugin.

**Since:** 0.1.0

--------------------


### Interfaces


#### JitsiMeetJoinOptions

| Prop                   | Type                                                                                      | Description                                                                                                                                                                                                   | Default            | Since |
| ---------------------- | ----------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------ | ----- |
| **`serverURL`**        | <code>string</code>                                                                       | Jitsi deployment, e.g. `https://meet.example.com`.                                                                                                                                                            |                    | 0.1.0 |
| **`room`**             | <code>string</code>                                                                       | Room name, as the IFrame API's `roomName`.                                                                                                                                                                    |                    | 0.1.0 |
| **`token`**            | <code>string</code>                                                                       | JWT, for deployments with token authentication.                                                                                                                                                               |                    | 0.1.0 |
| **`subject`**          | <code>string</code>                                                                       | Conference subject shown in the call.                                                                                                                                                                         |                    | 0.1.0 |
| **`lang`**             | <code>string</code>                                                                       | UI language (`en`, `fr`, `es`…), passed as the `defaultLanguage` config override.                                                                                                                             |                    | 0.1.0 |
| **`audioMuted`**       | <code>boolean</code>                                                                      | Join with the microphone off.                                                                                                                                                                                 | <code>false</code> | 0.1.0 |
| **`videoMuted`**       | <code>boolean</code>                                                                      | Join with the camera off.                                                                                                                                                                                     | <code>false</code> | 0.1.0 |
| **`userInfo`**         | <code><a href="#jitsimeetuserinfo">JitsiMeetUserInfo</a></code>                           | Local participant's name, email and avatar.                                                                                                                                                                   |                    | 0.1.0 |
| **`pictureInPicture`** | <code>boolean</code>                                                                      | System Picture-in-Picture: from the call's PiP button, and automatically when the user leaves the app. Overrides the `pip.enabled` feature flag. On iOS, always off on devices that don't support it.         | <code>true</code>  | 0.1.0 |
| **`featureFlags`**     | <code>{ [flag: string]: string \| number \| boolean; }</code>                             | Jitsi Meet SDK feature flags, e.g. `{ "prejoinpage.enabled": false, "invite.enabled": false }`. Names: `react/features/base/flags/constants.ts` in the jitsi-meet repository. Numbers are passed as integers. |                    | 0.1.0 |
| **`configOverrides`**  | <code>{ [key: string]: <a href="#jitsimeetconfigvalue">JitsiMeetConfigValue</a>; }</code> | Overrides of the deployment's `config.js`, e.g. `{ "disableDeepLinking": true }`. On Android, objects aren't supported, and arrays must contain strings only.                                                 |                    | 0.1.0 |


#### JitsiMeetUserInfo

Local participant, as shown to the other participants.

| Prop              | Type                | Description       | Since |
| ----------------- | ------------------- | ----------------- | ----- |
| **`displayName`** | <code>string</code> |                   | 0.1.0 |
| **`email`**       | <code>string</code> |                   | 0.1.0 |
| **`avatarURL`**   | <code>string</code> | Avatar image URL. | 0.1.0 |


#### PluginListenerHandle

| Prop         | Type                                      |
| ------------ | ----------------------------------------- |
| **`remove`** | <code>() =&gt; Promise&lt;void&gt;</code> |


#### ConferenceTerminatedEvent

| Prop        | Type                | Description                                                                                                                                                   | Since |
| ----------- | ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----- |
| **`error`** | <code>string</code> | Set when the conference ended on an error (lib-jitsi-meet error name), e.g. `conference.destroyed`, `connection.passwordRequired`, `connection.droppedError`. | 0.1.0 |


### Type Aliases


#### JitsiMeetConfigValue

Value of a config override.

<code>boolean | number | string | string[] | { [key: string]: unknown }</code>

</docgen-api>
