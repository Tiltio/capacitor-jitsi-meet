// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TiltioCapacitorJitsiMeet",
    // Capacitor 9 minimum (Jitsi Meet SDK needs 15.1).
    platforms: [.iOS(.v16)],
    products: [
        .library(
            name: "TiltioCapacitorJitsiMeet",
            targets: ["JitsiMeetPlugin"])
    ],
    dependencies: [
        .package(url: "https://github.com/ionic-team/capacitor.git", from: "9.0.0"),
        // Pinned: the SDK bundles React Native and WebRTC, and the iOS PiP relies on their internals (see README).
        .package(url: "https://github.com/jitsi/jitsi-meet-ios-sdk-releases.git", exact: "13.3.4"),
        // The SDK's WebRTC (video track types), for the system PiP (`JitsiSystemPip`). Pinned to the version the SDK
        // binary was built with.
        .package(url: "https://github.com/jitsi/webrtc", exact: "155.0.1"),
        // Not used by the plugin: pins the SDK's Giphy dependency, declared `from: "2.2.16"`. The SDK binary was built
        // with 2.2.16; a newer one fails to load ("Symbol not found: ...GiphyUISDK..."). The target below lists its
        // product, otherwise SwiftPM drops this unused dependency, and its pin with it.
        .package(url: "https://github.com/Giphy/giphy-ios-sdk", exact: "2.2.16")
    ],
    targets: [
        .target(
            name: "JitsiMeetPlugin",
            dependencies: [
                .product(name: "Capacitor", package: "capacitor"),
                .product(name: "JitsiMeetSDK", package: "jitsi-meet-ios-sdk-releases"),
                .product(name: "WebRTC", package: "webrtc"),
                // Only there to apply the Giphy pin above.
                .product(name: "GiphyUISDK", package: "giphy-ios-sdk")
            ],
            path: "ios/Sources/JitsiMeetPlugin"),
        .testTarget(
            name: "JitsiMeetPluginTests",
            dependencies: ["JitsiMeetPlugin"],
            path: "ios/Tests/JitsiMeetPluginTests")
    ]
)
