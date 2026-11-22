import ObjectiveC
import UIKit

/**
 * Keeps the conference "in the foreground" as far as Jitsi knows, during system Picture-in-Picture. With the app in
 * the background, Jitsi's React Native UI stops receiving video (`lastN` set to 0): the PiP window would freeze on the
 * last frame. While `holdActive` is true, React Native's app state module (`RCTAppState`, bundled in the SDK) ignores
 * going to the background; coming back to the foreground is passed through.
 *
 * If an SDK version no longer has this module or method, nothing is intercepted: PiP freezes in the background again,
 * with no other effect.
 */
enum JitsiAppStateGuard {
    /** Conference open: going to the background isn't passed to Jitsi. */
    static var holdActive = false

    private static var installed = false
    private static let ignored: Set<Notification.Name> = [
        UIApplication.willResignActiveNotification,
        UIApplication.didEnterBackgroundNotification,
    ]

    /** Intercepts `-[RCTAppState handleAppStateDidChange:]`, once. Call on the main thread. */
    static func install() {
        guard !installed, let moduleClass = NSClassFromString("RCTAppState") else { return }
        let selector = NSSelectorFromString("handleAppStateDidChange:")
        guard let method = class_getInstanceMethod(moduleClass, selector) else { return }
        installed = true

        typealias Handler = @convention(c) (AnyObject, Selector, NSNotification) -> Void
        let original = unsafeBitCast(method_getImplementation(method), to: Handler.self)
        let replacement: @convention(block) (AnyObject, NSNotification) -> Void = { module, notification in
            if holdActive && ignored.contains(notification.name) { return }
            original(module, selector, notification)
        }
        method_setImplementation(method, imp_implementationWithBlock(replacement))
    }
}
