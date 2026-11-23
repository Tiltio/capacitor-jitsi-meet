import AVKit
import Capacitor
import JitsiMeetSDK
import UIKit

/**
 * Jitsi Meet conference in a native full-screen view (Jitsi Meet SDK), over the Capacitor WebView. System
 * Picture-in-Picture (`JitsiSystemPip`, which the SDK doesn't provide on iOS): when leaving the app, or from the call's
 * PiP button — the video then floats over the app, which stays usable. Events sent to JavaScript: `conferenceJoined`,
 * `conferenceTerminated` (`error` when it ended on an error), `readyToClose`.
 */
@objc(JitsiMeetPlugin)
public class JitsiMeetPlugin: CAPPlugin, CAPBridgedPlugin, JitsiMeetViewDelegate {
    public let identifier = "JitsiMeetPlugin"
    public let jsName = "JitsiMeet"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "join", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "leave", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "expand", returnType: CAPPluginReturnPromise)
    ]

    /** Time left to the conference to hang up cleanly before its view is removed. */
    private static let hangUpGrace: TimeInterval = 1.5

    /** Full-screen layer of the conference, over the WebView; hidden during PiP started from the app. */
    private var overlay: UIView?
    private var jitsiView: JitsiMeetView?
    /** System Picture-in-Picture; `nil` when disabled or not supported by the device. */
    private var systemPip: JitsiSystemPip?
    /** `lockPortraitOnPhone` plugin config: iPhone in portrait, except during a full-screen conference. */
    private var lockPortraitOnPhone = false

    override public func load() {
        lockPortraitOnPhone = getConfig().getBoolean("lockPortraitOnPhone", false)
        DispatchQueue.main.async {
            self.setFullScreen(false)
        }
    }

    @objc func join(_ call: CAPPluginCall) {
        let options: JitsiMeetOptions
        switch JitsiMeetOptions.parse(call.options ?? [:]) {
        case .success(let parsed):
            options = parsed
        case .failure(.missingServerOrRoom):
            call.reject("serverURL and room are required")
            return
        case .failure(.invalidServerURL):
            call.reject("serverURL is not a valid URL")
            return
        }

        DispatchQueue.main.async {
            guard let host = self.bridge?.viewController?.view else {
                call.reject("App view not found")
                return
            }
            // A conference already open makes way for the new one.
            self.tearDown(hangUp: true)

            let pipEnabled = options.pictureInPicture && AVPictureInPictureController.isPictureInPictureSupported()
            let conferenceOptions = JitsiMeetConferenceOptions.fromBuilder { builder in
                Self.apply(options, to: builder)
                builder.setFeatureFlag("pip.enabled", withBoolean: pipEnabled)
            }

            let view = JitsiMeetView()
            view.delegate = self
            let overlay = UIView(frame: host.bounds)
            overlay.backgroundColor = .black
            overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.frame = overlay.bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            overlay.addSubview(view)
            host.addSubview(overlay)
            self.overlay = overlay
            self.jitsiView = view
            view.join(conferenceOptions)

            if pipEnabled, let pip = JitsiSystemPip(sourceView: view) {
                pip.onStartFromApp = { [weak self] in self?.showCall(false) }
                pip.onRestore = { [weak self] in self?.showCall(true) }
                self.systemPip = pip
                // PiP possible: Jitsi must keep receiving video in the background.
                JitsiAppStateGuard.install()
                JitsiAppStateGuard.holdActive = true
            }
            self.setFullScreen(true)
            call.resolve()
        }
    }

    @objc func leave(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            self.tearDown(hangUp: true)
            call.resolve()
        }
    }

    /** Brings the conference back full screen: stops PiP, or shows the conference again if it was hidden. */
    @objc func expand(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            if self.systemPip?.isActive == true {
                self.systemPip?.stopPictureInPicture()
            }
            self.showCall(true)
            call.resolve()
        }
    }

    private static func apply(_ options: JitsiMeetOptions, to builder: JitsiMeetConferenceOptionsBuilder) {
        builder.serverURL = options.serverURL
        builder.room = options.room
        builder.token = options.token
        builder.setAudioMuted(options.audioMuted)
        builder.setVideoMuted(options.videoMuted)
        if let subject = options.subject {
            builder.setSubject(subject)
        }
        if options.displayName != nil || options.email != nil || options.avatarURL != nil {
            builder.userInfo = JitsiMeetUserInfo(
                displayName: options.displayName, andEmail: options.email, andAvatar: options.avatarURL)
        }
        if let lang = options.lang {
            builder.setConfigOverride("defaultLanguage", withValue: lang)
        }
        for (name, value) in options.featureFlags {
            switch value {
            case .bool(let bool): builder.setFeatureFlag(name, withBoolean: bool)
            case .other(let object): builder.setFeatureFlag(name, withValue: object)
            }
        }
        for (name, value) in options.configOverrides {
            switch value {
            case .bool(let bool): builder.setConfigOverride(name, withBoolean: bool)
            case .other(let object): builder.setConfigOverride(name, withValue: object)
            }
        }
    }

    /**
     * Conference shown full screen, or hidden (PiP started from the app: the app is usable, the video floats over
     * it).
     */
    private func showCall(_ visible: Bool) {
        guard let overlay = overlay else { return }
        overlay.isHidden = !visible
        setFullScreen(visible)
    }

    /**
     * Removes the conference from the screen. When JavaScript asked to hang up, events are no longer sent: it already
     * knows the conference is closing. The view stays for a moment (hidden), so the room is left cleanly.
     */
    private func tearDown(hangUp: Bool) {
        guard let view = jitsiView, let overlay = overlay else { return }
        jitsiView = nil
        self.overlay = nil
        systemPip?.stop()
        systemPip = nil
        JitsiAppStateGuard.holdActive = false
        setFullScreen(false)
        view.delegate = nil
        if hangUp {
            view.hangUp()
            overlay.isHidden = true
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.hangUpGrace) { [weak self] in
                overlay.removeFromSuperview()
                self?.releaseReactNativeIfIdle()
            }
        } else {
            overlay.removeFromSuperview()
            releaseReactNativeIfIdle()
        }
    }

    /**
     * Frees the SDK's React Native runtime once the conference view is gone, as the SDK samples do: it would otherwise
     * stay in memory until the app is killed. Skipped when another conference opened meanwhile (joined during the
     * hang-up grace): it uses that runtime. The next `join` recreates it.
     */
    private func releaseReactNativeIfIdle() {
        guard jitsiView == nil else { return }
        JitsiMeet.sharedInstance().destroyReactNative()
    }

    /**
     * Full-screen conference: status bar hidden and, with `lockPortraitOnPhone`, landscape allowed on iPhone.
     * Otherwise (PiP, conference closed): status bar visible and, with `lockPortraitOnPhone`, back to portrait.
     */
    private func setFullScreen(_ fullScreen: Bool) {
        guard let controller = bridge?.viewController as? CAPBridgeViewController else { return }
        controller.setStatusBarVisible(!fullScreen)
        guard lockPortraitOnPhone, UIDevice.current.userInterfaceIdiom == .phone else { return }
        let orientations: [UIInterfaceOrientation] = fullScreen
            ? [.portrait, .landscapeLeft, .landscapeRight]
            : [.portrait]
        controller.supportedOrientations = orientations.map { $0.rawValue }
        if #available(iOS 16.0, *) {
            controller.setNeedsUpdateOfSupportedInterfaceOrientations()
            if !fullScreen, let scene = controller.view.window?.windowScene {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) { _ in }
            }
        } else {
            UIViewController.attemptRotationToDeviceOrientation()
        }
    }

    // MARK: - JitsiMeetViewDelegate

    @objc(conferenceJoined:)
    public func conferenceJoined(_ data: [AnyHashable: Any]!) {
        notifyListeners("conferenceJoined", data: [:])
    }

    @objc(conferenceTerminated:)
    public func conferenceTerminated(_ data: [AnyHashable: Any]!) {
        var payload: [String: Any] = [:]
        if let error = data?["error"] {
            payload["error"] = String(describing: error)
        }
        notifyListeners("conferenceTerminated", data: payload)
    }

    @objc(readyToClose:)
    public func ready(toClose data: [AnyHashable: Any]!) {
        DispatchQueue.main.async {
            self.tearDown(hangUp: false)
            self.notifyListeners("readyToClose", data: [:])
        }
    }

    /** The call's PiP button (shown because this delegate implements it): starts the system PiP. */
    @objc(enterPictureInPicture:)
    public func enterPicture(inPicture data: [AnyHashable: Any]!) {
        DispatchQueue.main.async {
            self.systemPip?.startPictureInPicture()
        }
    }
}
