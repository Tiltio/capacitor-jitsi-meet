import AVKit
import CoreMedia
import UIKit
import WebRTC

/**
 * System Picture-in-Picture for the conference: over the app (started from the call's PiP button) or over other apps
 * (when leaving the app). The Jitsi SDK doesn't provide it on iOS; it's built here with Apple's API
 * (`AVPictureInPictureVideoCallViewController`), fed with the video shown large in the conference.
 *
 * The SDK doesn't expose its video streams: the plugin reads the track (`videoTrack`) of the conference's largest video
 * view (`RTCVideoView`, from react-native-webrtc, bundled in the SDK) and subscribes to it as one more renderer. If an
 * SDK version no longer provides it, the window stays black, with no other effect. In the background, Jitsi would stop
 * receiving video: `JitsiAppStateGuard` keeps it "in the foreground".
 */
final class JitsiSystemPip: NSObject, AVPictureInPictureControllerDelegate {
    /** Objective-C class of the conference's video views (react-native-webrtc). */
    private static let videoViewClass = "RTCVideoView"
    /** How often the large video is looked up (it changes with the speaker or a screen share). */
    private static let scanInterval: TimeInterval = 1

    /** PiP started from the app (call's PiP button): the full-screen conference must hide. */
    var onStartFromApp: (() -> Void)?
    /** Back to the app from the PiP window: the full-screen conference must come back. */
    var onRestore: (() -> Void)?

    var isActive: Bool { controller?.isPictureInPictureActive ?? false }

    private let sourceView: UIView
    private let renderer = SampleBufferRenderer()
    private let callController = AVPictureInPictureVideoCallViewController()
    private var controller: AVPictureInPictureController?
    private var track: RTCVideoTrack?
    private var scanTimer: Timer?

    init?(sourceView: UIView) {
        guard AVPictureInPictureController.isPictureInPictureSupported() else { return nil }
        self.sourceView = sourceView
        super.init()

        let display = renderer.view
        display.frame = callController.view.bounds
        display.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        callController.view.addSubview(display)
        callController.preferredContentSize = CGSize(width: 16, height: 9)
        renderer.onSize = { [weak self] size in
            DispatchQueue.main.async { self?.callController.preferredContentSize = size }
        }

        let source = AVPictureInPictureController.ContentSource(
            activeVideoCallSourceView: sourceView, contentViewController: callController)
        let controller = AVPictureInPictureController(contentSource: source)
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        controller.delegate = self
        self.controller = controller

        scan()
        scanTimer = Timer.scheduledTimer(withTimeInterval: Self.scanInterval, repeats: true) { [weak self] _ in
            self?.scan()
        }
    }

    func startPictureInPicture() {
        controller?.startPictureInPicture()
    }

    func stopPictureInPicture() {
        controller?.stopPictureInPicture()
    }

    /** Stops PiP and unsubscribes from the video (conference closed). */
    func stop() {
        scanTimer?.invalidate()
        scanTimer = nil
        controller?.stopPictureInPicture()
        controller?.delegate = nil
        controller = nil
        follow(nil)
    }

    /**
     * Follows the video shown large: the conference's largest visible video view. With the conference hidden (PiP) or
     * the app in the background, the conference no longer shows its video views: the followed track is kept.
     */
    private func scan() {
        guard UIApplication.shared.applicationState == .active, !isActive else { return }
        guard let next = largestVideoView(in: sourceView).flatMap({ $0.value(forKey: "videoTrack") as? RTCVideoTrack })
        else { return }
        follow(next)
    }

    private func follow(_ next: RTCVideoTrack?) {
        guard next !== track else { return }
        track?.remove(renderer)
        track = next
        next?.add(renderer)
    }

    private func largestVideoView(in root: UIView) -> UIView? {
        var best: UIView?
        var bestArea: CGFloat = 0
        var stack = [root]
        while let view = stack.popLast() {
            if NSStringFromClass(type(of: view)) == Self.videoViewClass,
               !view.isHidden, view.alpha > 0, view.window != nil,
               view.responds(to: NSSelectorFromString("videoTrack")) {
                let area = view.bounds.width * view.bounds.height
                if area > bestArea {
                    best = view
                    bestArea = area
                }
                continue
            }
            stack.append(contentsOf: view.subviews)
        }
        return best
    }

    // MARK: - AVPictureInPictureControllerDelegate

    func pictureInPictureControllerWillStartPictureInPicture(_ controller: AVPictureInPictureController) {
        renderer.active = true
        if UIApplication.shared.applicationState == .active {
            onStartFromApp?()
        }
    }

    func pictureInPictureController(
        _ controller: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error
    ) {
        NSLog("[JitsiMeet] Picture-in-Picture failed to start: %@", error.localizedDescription)
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        renderer.active = false
    }

    func pictureInPictureController(
        _ controller: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void
    ) {
        onRestore?()
        completionHandler(true)
    }
}

/**
 * Receives the video frames (WebRTC) and shows them in an `AVSampleBufferDisplayLayer`. Out of PiP, one frame per
 * second is enough (the one the system shows when PiP starts); in PiP, every frame — except while the previous one is
 * still being processed: it's dropped rather than building up lag.
 */
private final class SampleBufferRenderer: NSObject, RTCVideoRenderer {
    private final class DisplayView: UIView {
        override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
        var displayLayer: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }
    }

    private static let idleFrameInterval: CFTimeInterval = 1

    let view: UIView = DisplayView()
    /** Frame size, for the window's aspect ratio. */
    var onSize: ((CGSize) -> Void)?
    /** PiP open: every frame goes through. */
    var active = false

    private let displayLayer: AVSampleBufferDisplayLayer
    private let queue = DispatchQueue(label: "fr.tiltio.capacitor.jitsimeet.pip", qos: .userInteractive)
    private let lock = NSLock()
    private var busy = false
    private var lastFrameAt: CFTimeInterval = 0
    private var lastSize: CGSize = .zero
    private var lastRotation: RTCVideoRotation = ._0
    private var pool: CVPixelBufferPool?
    private var poolSize: CGSize = .zero

    override init() {
        displayLayer = (view as! DisplayView).displayLayer
        super.init()
        displayLayer.videoGravity = .resizeAspect
        view.backgroundColor = .black
    }

    func setSize(_ size: CGSize) {}

    func renderFrame(_ frame: RTCVideoFrame?) {
        guard let frame = frame else { return }
        let now = CACurrentMediaTime()
        lock.lock()
        let skip = busy || (!active && now - lastFrameAt < Self.idleFrameInterval)
        if !skip {
            busy = true
            lastFrameAt = now
        }
        lock.unlock()
        if skip { return }
        queue.async {
            self.display(frame)
            self.lock.lock()
            self.busy = false
            self.lock.unlock()
        }
    }

    private func display(_ frame: RTCVideoFrame) {
        guard let pixelBuffer = pixelBuffer(of: frame), let sample = sampleBuffer(of: pixelBuffer) else { return }

        let rotated = frame.rotation == ._90 || frame.rotation == ._270
        let size = rotated
            ? CGSize(width: CGFloat(frame.height), height: CGFloat(frame.width))
            : CGSize(width: CGFloat(frame.width), height: CGFloat(frame.height))
        if size != lastSize {
            lastSize = size
            onSize?(size)
        }
        if frame.rotation != lastRotation {
            lastRotation = frame.rotation
            let angle = CGFloat(frame.rotation.rawValue) * .pi / 180
            DispatchQueue.main.async { self.displayLayer.setAffineTransform(CGAffineTransform(rotationAngle: angle)) }
        }
        // In the background, the layer pauses: it only resumes after a `flush`.
        if displayLayer.status == .failed || displayLayer.requiresFlushToResumeDecoding { displayLayer.flush() }
        displayLayer.enqueue(sample)
    }

    /** Hardware decoder frame as is; otherwise (VP8, VP9: I420), converted to NV12. */
    private func pixelBuffer(of frame: RTCVideoFrame) -> CVPixelBuffer? {
        if let buffer = frame.buffer as? RTCCVPixelBuffer, !buffer.requiresCropping() {
            return buffer.pixelBuffer
        }
        let i420 = frame.buffer.toI420()
        let width = Int(i420.width)
        let height = Int(i420.height)
        guard width > 0, height > 0, let output = makePixelBuffer(width: width, height: height) else { return nil }

        CVPixelBufferLockBaseAddress(output, [])
        defer { CVPixelBufferUnlockBaseAddress(output, []) }
        guard let yDest = CVPixelBufferGetBaseAddressOfPlane(output, 0)?.assumingMemoryBound(to: UInt8.self),
              let uvDest = CVPixelBufferGetBaseAddressOfPlane(output, 1)?.assumingMemoryBound(to: UInt8.self) else {
            return nil
        }
        let yDestStride = CVPixelBufferGetBytesPerRowOfPlane(output, 0)
        let uvDestStride = CVPixelBufferGetBytesPerRowOfPlane(output, 1)
        let ySrc = i420.dataY
        let uSrc = i420.dataU
        let vSrc = i420.dataV
        let yStride = Int(i420.strideY)
        let uStride = Int(i420.strideU)
        let vStride = Int(i420.strideV)

        for row in 0..<height {
            memcpy(yDest + row * yDestStride, ySrc + row * yStride, width)
        }
        let chromaWidth = Int(i420.chromaWidth)
        let chromaHeight = Int(i420.chromaHeight)
        for row in 0..<chromaHeight {
            let u = uSrc + row * uStride
            let v = vSrc + row * vStride
            let dest = uvDest + row * uvDestStride
            for col in 0..<chromaWidth {
                dest[col * 2] = u[col]
                dest[col * 2 + 1] = v[col]
            }
        }
        return output
    }

    private func makePixelBuffer(width: Int, height: Int) -> CVPixelBuffer? {
        let size = CGSize(width: width, height: height)
        if pool == nil || poolSize != size {
            let attributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
            ]
            var created: CVPixelBufferPool?
            CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &created)
            pool = created
            poolSize = size
        }
        guard let pool = pool else { return nil }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        return buffer
    }

    private func sampleBuffer(of pixelBuffer: CVPixelBuffer) -> CMSampleBuffer? {
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: nil, imageBuffer: pixelBuffer, formatDescriptionOut: &format)
        guard let format = format else { return nil }
        var timing = CMSampleTimingInfo(
            duration: .invalid,
            presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
            decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(
            allocator: nil, imageBuffer: pixelBuffer, formatDescription: format, sampleTiming: &timing,
            sampleBufferOut: &sample)
        guard let sample = sample else { return nil }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(
                dict,
                Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        return sample
    }
}
