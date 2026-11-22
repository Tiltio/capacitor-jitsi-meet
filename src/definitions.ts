/// <reference types="@capacitor/cli" />

import type { PluginListenerHandle } from '@capacitor/core';

declare module '@capacitor/cli' {
  export interface PluginsConfig {
    /**
     * Read once, when the app starts.
     */
    JitsiMeet?: {
      /**
       * iPhone only: keep the app in portrait, and allow landscape only while a conference is full screen.
       *
       * Landscape must be allowed in the app's `Info.plist` (`UISupportedInterfaceOrientations`). iPad orientations
       * are never changed.
       *
       * @default false
       * @since 0.1.0
       * @example true
       */
      lockPortraitOnPhone?: boolean;
    };
  }
}

/**
 * Value of a config override.
 *
 * @since 0.1.0
 */
export type JitsiMeetConfigValue = boolean | number | string | string[] | { [key: string]: unknown };

/**
 * Local participant, as shown to the other participants.
 *
 * @since 0.1.0
 */
export interface JitsiMeetUserInfo {
  /**
   * @since 0.1.0
   */
  displayName?: string;
  /**
   * @since 0.1.0
   */
  email?: string;
  /**
   * Avatar image URL.
   *
   * @since 0.1.0
   */
  avatarURL?: string;
}

/**
 * @since 0.1.0
 */
export interface JitsiMeetJoinOptions {
  /**
   * Jitsi deployment, e.g. `https://meet.example.com`.
   *
   * @since 0.1.0
   */
  serverURL: string;
  /**
   * Room name, as the IFrame API's `roomName`.
   *
   * @since 0.1.0
   */
  room: string;
  /**
   * JWT, for deployments with token authentication.
   *
   * @since 0.1.0
   */
  token?: string;
  /**
   * Conference subject shown in the call.
   *
   * @since 0.1.0
   */
  subject?: string;
  /**
   * UI language (`en`, `fr`, `es`…), passed as the `defaultLanguage` config override.
   *
   * @since 0.1.0
   */
  lang?: string;
  /**
   * Join with the microphone off.
   *
   * @default false
   * @since 0.1.0
   */
  audioMuted?: boolean;
  /**
   * Join with the camera off.
   *
   * @default false
   * @since 0.1.0
   */
  videoMuted?: boolean;
  /**
   * Local participant's name, email and avatar.
   *
   * @since 0.1.0
   */
  userInfo?: JitsiMeetUserInfo;
  /**
   * System Picture-in-Picture: from the call's PiP button, and automatically when the user leaves the app.
   * Overrides the `pip.enabled` feature flag.
   *
   * On iOS, always off on devices that don't support it.
   *
   * @default true
   * @since 0.1.0
   */
  pictureInPicture?: boolean;
  /**
   * Jitsi Meet SDK feature flags, e.g. `{ "prejoinpage.enabled": false, "invite.enabled": false }`.
   *
   * Names: `react/features/base/flags/constants.ts` in the jitsi-meet repository. Numbers are passed as integers.
   *
   * @since 0.1.0
   */
  featureFlags?: { [flag: string]: boolean | number | string };
  /**
   * Overrides of the deployment's `config.js`, e.g. `{ "disableDeepLinking": true }`.
   *
   * On Android, objects aren't supported, and arrays must contain strings only.
   *
   * @since 0.1.0
   */
  configOverrides?: { [key: string]: JitsiMeetConfigValue };
}

/**
 * @since 0.1.0
 */
export interface ConferenceTerminatedEvent {
  /**
   * Set when the conference ended on an error (lib-jitsi-meet error name), e.g. `conference.destroyed`,
   * `connection.passwordRequired`, `connection.droppedError`.
   *
   * @since 0.1.0
   */
  error?: string;
}

export interface JitsiMeetPlugin {
  /**
   * Opens the conference full screen, over the app. Replaces a conference already open.
   *
   * Resolves once the call screen is shown, not when the room is joined (see `conferenceJoined`).
   *
   * Not available on the web: use the Jitsi IFrame API.
   *
   * @since 0.1.0
   */
  join(options: JitsiMeetJoinOptions): Promise<void>;

  /**
   * Hangs up and closes the conference.
   *
   * On Android, resolves once the call screen is closed (3 s max). On iOS, no event is emitted for a conference
   * closed by `leave()`.
   *
   * @since 0.1.0
   */
  leave(): Promise<void>;

  /**
   * Brings the conference back full screen: out of Picture-in-Picture, or after the user left the call screen.
   * Does nothing without a conference.
   *
   * @since 0.1.0
   */
  expand(): Promise<void>;

  /**
   * The local participant joined the room.
   *
   * @since 0.1.0
   */
  addListener(eventName: 'conferenceJoined', listenerFunc: () => void): Promise<PluginListenerHandle>;

  /**
   * The conference ended. `error` is set when it ended on an error.
   *
   * @since 0.1.0
   */
  addListener(
    eventName: 'conferenceTerminated',
    listenerFunc: (event: ConferenceTerminatedEvent) => void,
  ): Promise<PluginListenerHandle>;

  /**
   * The call screen is closed (hang up, conference ended, error). Always the last event of a conference.
   *
   * @since 0.1.0
   */
  addListener(eventName: 'readyToClose', listenerFunc: () => void): Promise<PluginListenerHandle>;

  /**
   * Removes all listeners for this plugin.
   *
   * @since 0.1.0
   */
  removeAllListeners(): Promise<void>;
}
