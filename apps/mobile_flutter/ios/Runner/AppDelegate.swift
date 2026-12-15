import AVFoundation
import BackgroundTasks
import CoreLocation
import Firebase
import Flutter
import Photos
import SafariServices
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {

    // Stored as properties so ARC doesn't release channels after setup returns.
    private var photoMethodChannel: FlutterMethodChannel?
    private var photoEventChannel: FlutterEventChannel?
    private var aiTitlePlugin: AnyObject? // holds AiTitlePlugin on iOS 26+
    private var landmarkImagePlugin: AnyObject? // holds LandmarkImagePlugin on iOS 18.1+
    private var heroAnalysisChannel: FlutterMethodChannel?
    private var checkoutBrowserChannel: FlutterMethodChannel?
    private let heroAnalyzer = HeroImageAnalyzer()
    private let thumbnailPlugin = ThumbnailPlugin()

    // Set when the Dart side cancels the scan stream (user backs out of
    // ScanScreen or backgrounds the app mid-scan). Without this, the
    // enumerateObjects walk below previously always ran to completion
    // regardless of cancellation — wasted CPU/battery on a large library
    // with nothing left listening for the result.
    private var scanCancelled = false

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        FirebaseApp.configure()
        GeneratedPluginRegistrant.register(with: self)
        configureAudioSession()
        setupChannels()
        registerBackgroundTasks()
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    /// Fixes the touch-freeze that occurs after sharing via Messages.
    ///
    /// Sequence that causes the freeze:
    ///   1. Share sheet opens (UIActivityViewController).
    ///   2. User taps Messages → SHSheetRemoteCustomViewController (Messages share
    ///      extension) is presented as a form sheet inside the activity controller.
    ///   3. User taps Send → the extension starts its dismiss animation.
    ///   4. iOS opens the full Messages app mid-animation → our app backgrounds →
    ///      UIKit freezes the dismiss animation at that frame.
    ///   5. The Messages extension process terminates (XPC connection invalidated).
    ///   6. User returns → applicationDidBecomeActive fires.
    ///
    /// The _UIFormSheetPresentationController for the Messages extension is now
    /// permanently stuck "transitioning" (its process is gone). Any call to
    /// dismiss() on the parent UIActivityViewController is silently rejected with
    /// "Trying to dismiss while transitioning". The invisible ghost VC stays in
    /// the hierarchy and intercepts every touch → app appears frozen.
    ///
    /// Fix (two steps):
    ///   Step 1 — immediately set isUserInteractionEnabled = false on the stuck
    ///            VC's view so touch events fall through to Flutter. User can
    ///            interact with the app straight away.
    ///   Step 2 — retry dismiss() with back-off delays; the internal transitioning
    ///            flag may clear asynchronously as UIKit settles. If all retries
    ///            fail (remote process is gone and state is permanent), hide the
    ///            view as a last resort.
    /// Force-dismisses any UIActivityViewController before iOS can start its own
    /// animated dismiss.
    ///
    /// When sharing via Messenger, Meta's app opens (Roavvy is backgrounded) while
    /// UIActivityViewController is still in the VC hierarchy. When Roavvy returns to
    /// foreground, iOS tries an *animated* dismiss of the Messenger form sheet. The
    /// dismiss animation blocks because the Messenger extension XPC process has died
    /// — UIKit hangs forever waiting for the extension to animate its view away.
    ///
    /// Firing a *non-animated* dismiss here — in applicationWillEnterForeground,
    /// before iOS queues its own animated dismiss — bypasses the XPC coordination
    /// that causes the deadlock. UIKit tears down the view hierarchy immediately
    /// without waiting for the extension process.
    override func applicationWillEnterForeground(_ application: UIApplication) {
        super.applicationWillEnterForeground(application)
        guard
            let rootVC = window?.rootViewController,
            rootVC.presentedViewController is UIActivityViewController
        else { return }
        rootVC.presentedViewController?.dismiss(animated: false, completion: nil)
    }

    override func applicationDidBecomeActive(_ application: UIApplication) {
        super.applicationDidBecomeActive(application)
        DispatchQueue.main.async { [weak self] in
            self?.cleanupStuckShareSheet()
        }
    }

    private func cleanupStuckShareSheet() {
        guard let rootVC = window?.rootViewController else { return }

        // Guard: only a share sheet (UIActivityViewController, with whatever
        // extension it presented) can get stuck this way. Anything else that
        // is presented is working normally and must be left alone — above
        // all the in-app checkout browser (SFSafariViewController): paying
        // there takes the app inactive and active again (Face ID / Apple Pay,
        // password autofill, a bank's 3-D Secure app, the "Open in Roavvy?"
        // prompt). Running this cleanup then dismissed the checkout early and
        // left its container with touches disabled, so every Roavvy screen
        // afterwards ignored taps (M294).
        guard rootVC.presentedViewController is UIActivityViewController else { return }

        // Step 1: Immediately restore touch delivery to Flutter.
        //
        // During modal presentation UIKit disables the presenting VC's view so
        // touches land on the modal. If the dismiss animation gets stuck (e.g.
        // the share-extension XPC process dies), UIKit never re-enables it.
        // Explicitly setting it back to true lets Flutter receive input right away.
        rootVC.view.isUserInteractionEnabled = true

        // Step 2: Disable touch interception across ALL stuck presentation layers.
        //
        // The chain can be:
        //   rootVC → UIActivityViewController → SHSheetRemoteCustomViewController
        //
        // We walk the entire presentedViewController chain so every stuck layer
        // (not just UIActivityViewController) has its view disabled.
        var vc: UIViewController? = rootVC.presentedViewController
        while let presentedVC = vc {
            presentedVC.view.isUserInteractionEnabled = false
            vc = presentedVC.presentedViewController
        }

        // Also disable non-Flutter UITransitionView subviews added to our window.
        let flutterView = rootVC.view
        window?.subviews
            .filter { $0 !== flutterView }
            .forEach { $0.isUserInteractionEnabled = false }

        // Also disable extra UIWindows (some share extensions use a separate window).
        extraWindows().forEach { $0.isUserInteractionEnabled = false }

        // Step 3: Retry proper VC dismissal with back-off.
        if let presentedVC = rootVC.presentedViewController {
            retryDismiss(presentedVC, delays: [0.3, 0.6, 1.0, 2.0])
        }
    }

    /// Returns every UIWindow in the app EXCEPT our own main window.
    private func extraWindows() -> [UIWindow] {
        let main = self.window
        if #available(iOS 13.0, *) {
            return UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .filter { $0 !== main }
        } else {
            return UIApplication.shared.windows.filter { $0 !== main }
        }
    }

    /// Attempts `dismiss(animated:false)` on `vc`, retrying after each delay if
    /// the VC is still in the hierarchy. Falls back to hiding and removing
    /// animations from stuck views if all retries fail.
    ///
    /// Note: we intentionally do NOT guard on `isBeingDismissed`. The stuck VC
    /// is in a permanent mid-transition state — calling dismiss() produces a
    /// "Trying to dismiss while transitioning" warning but is otherwise safe.
    /// Repeated calls are the only way to clear the transition lock once the
    /// extension XPC process has died.
    private func retryDismiss(_ vc: UIViewController, delays: [TimeInterval]) {
        guard !delays.isEmpty else {
            // All retries exhausted — remove stuck animations and hide views.
            let flutterView = window?.rootViewController?.view
            window?.subviews
                .filter { $0 !== flutterView }
                .forEach {
                    $0.layer.removeAllAnimations()
                    $0.isHidden = true
                }
            extraWindows().forEach {
                $0.layer.removeAllAnimations()
                $0.isHidden = true
            }
            return
        }
        let delay = delays[0]
        let remaining = Array(delays.dropFirst())
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self, weak vc] in
            guard let self, let vc else { return }
            guard vc.presentingViewController != nil else { return } // already gone
            vc.dismiss(animated: false, completion: nil)
            self.retryDismiss(vc, delays: remaining)
        }
    }

    // MARK: - Audio session

    /// Configures AVAudioSession so celebration sounds play even when the
    /// device ringer switch is off. `.playback` with `.mixWithOthers` lets
    /// our sounds layer over background music without interrupting it.
    private func configureAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(
                .playback,
                mode: .default,
                options: .mixWithOthers
            )
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // Non-critical — audio simply falls back to system defaults.
        }
    }

    // MARK: - Background task

    private static let kNotificationRefreshTaskId = "com.roavvy.app.notification-refresh"

    /// Registers the BGAppRefreshTask that iOS uses to wake the app once a day
    /// to refresh the memory pulse notification batch — even when the app has
    /// not been opened. Without this, the 64-slot batch runs dry after ~2 months
    /// if the user never opens the app.
    private func registerBackgroundTasks() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.kNotificationRefreshTaskId,
            using: nil
        ) { [weak self] task in
            guard let self, let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self.handleNotificationRefresh(task: refreshTask)
        }
        // Schedule the first background refresh for ~24 hours from now.
        scheduleNotificationRefresh()
    }

    /// Handles the background app refresh by notifying the Dart layer via a
    /// method channel call, then immediately scheduling the next refresh.
    private func handleNotificationRefresh(task: BGAppRefreshTask) {
        // Schedule the next refresh before doing any work — iOS may
        // terminate us at any time and we must not lose the chain.
        scheduleNotificationRefresh()

        // Ask Dart to rescan the photo library and rebuild the notification
        // batch. The method returns as soon as scheduling is complete.
        guard let channel = self.photoMethodChannel else {
            task.setTaskCompleted(success: false)
            return
        }

        task.expirationHandler = {
            task.setTaskCompleted(success: false)
        }

        channel.invokeMethod("refreshMemoryPulseNotifications", arguments: nil) { result in
            let success = (result as? FlutterError) == nil
            task.setTaskCompleted(success: success)
        }
    }

    /// Submits a BGAppRefreshTaskRequest with a 24-hour earliest begin date.
    private func scheduleNotificationRefresh() {
        let request = BGAppRefreshTaskRequest(
            identifier: Self.kNotificationRefreshTaskId
        )
        request.earliestBeginDate = Date(timeIntervalSinceNow: 24 * 60 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Non-critical — the pre-scheduled batch still covers ~2 months.
        }
    }

    // MARK: - Channel setup

    private func setupChannels() {
        guard let registrar = registrar(forPlugin: "PhotoScan") else { return }
        let messenger = registrar.messenger()

        // Method channel — permission only.
        let methodChannel = FlutterMethodChannel(
            name: "roavvy/photo_scan",
            binaryMessenger: messenger
        )
        methodChannel.setMethodCallHandler { [weak self] call, result in
            if call.method == "requestPermission" {
                self?.requestPermission(result: result)
            } else if call.method == "openSettings" {
                self?.openSettings(result: result)
            } else if call.method == "refreshMemoryPulseNotifications" {
                // Called by BGAppRefreshTask to trigger a Dart-side
                // notification batch rebuild while the app is backgrounded.
                // Dart's MethodChannel handler in PhotoScanMethodChannel
                // calls scheduleAnniversaryNotifications and returns nil.
                result(nil)
            } else {
                result(FlutterMethodNotImplemented)
            }
        }
        photoMethodChannel = methodChannel

        // Event channel — streams per-photo GPS records during a scan.
        // Flutter subscribes via receiveBroadcastStream(args) which triggers onListen.
        let eventChannel = FlutterEventChannel(
            name: "roavvy/photo_scan/events",
            binaryMessenger: messenger
        )
        eventChannel.setStreamHandler(self)
        photoEventChannel = eventChannel

        // AI title generation channel (ADR-124).
        if #available(iOS 26.0, *) {
            aiTitlePlugin = AiTitlePlugin.register(with: messenger)
        }

        // Landmark image generation channel (M116).
        if #available(iOS 18.1, *) {
            landmarkImagePlugin = LandmarkImagePlugin.register(with: messenger)
        }

        // Hero image analysis channel (M89, ADR-134).
        let heroChannel = FlutterMethodChannel(
            name: "roavvy/hero_analysis",
            binaryMessenger: messenger
        )
        heroChannel.setMethodCallHandler { [weak self] call, result in
            guard let self = self else { return }
            switch call.method {
            case "analyseHeroCandidates":
                guard
                    let args = call.arguments as? [String: Any],
                    let tripId = args["tripId"] as? String,
                    let assetIds = args["assetIds"] as? [String]
                else {
                    result(FlutterError(
                        code: "INVALID_ARGS",
                        message: "analyseHeroCandidates requires tripId and assetIds",
                        details: nil
                    ))
                    return
                }
                self.heroAnalyzer.analyse(assetIds: assetIds, tripId: tripId) { results in
                    DispatchQueue.main.async { result(results) }
                }
            case "checkAssetsExist":
                guard
                    let args = call.arguments as? [String: Any],
                    let assetIds = args["assetIds"] as? [String]
                else {
                    result([])
                    return
                }
                let existing = self.heroAnalyzer.checkExistence(assetIds: assetIds)
                result(existing)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
        heroAnalysisChannel = heroChannel

        // Thumbnail fetch channel (M90, ADR-135).
        thumbnailPlugin.register(with: messenger)

        // M294: is the in-app checkout browser still on screen? The cart asks
        // while it waits for a payment, so closing Shopify's page without
        // paying returns the traveller to their cart instead of a spinner.
        let browserChannel = FlutterMethodChannel(
            name: "roavvy/checkout_browser",
            binaryMessenger: messenger
        )
        browserChannel.setMethodCallHandler { [weak self] call, result in
            guard call.method == "isOpen" else {
                result(FlutterMethodNotImplemented)
                return
            }
            var vc = self?.window?.rootViewController?.presentedViewController
            var open = false
            while let presented = vc {
                if presented is SFSafariViewController && !presented.isBeingDismissed {
                    open = true
                    break
                }
                vc = presented.presentedViewController
            }
            result(open)
        }
        checkoutBrowserChannel = browserChannel
    }

    // MARK: - Permission

    private func openSettings(result: @escaping FlutterResult) {
        DispatchQueue.main.async {
            guard let url = URL(string: UIApplication.openSettingsURLString) else {
                result(nil)
                return
            }
            UIApplication.shared.open(url)
            result(nil)
        }
    }

    private func requestPermission(result: @escaping FlutterResult) {
        if #available(iOS 14, *) {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                DispatchQueue.main.async { result(status.rawValue) }
            }
        } else {
            PHPhotoLibrary.requestAuthorization { status in
                DispatchQueue.main.async { result(status.rawValue) }
            }
        }
    }
}

// MARK: - FlutterStreamHandler

extension AppDelegate: FlutterStreamHandler {
    func onListen(
        withArguments arguments: Any?,
        eventSink events: @escaping FlutterEventSink
    ) -> FlutterError? {
        let args = arguments as? [String: Any]
        let limit = args?["limit"] as? Int ?? 2000
        // sinceDate: ISO 8601 string from Dart's DateTime.toIso8601String().
        // Dart always emits microseconds (e.g. "2026-04-24T10:30:00.123456Z"),
        // so we must enable .withFractionalSeconds; without it the default
        // ISO8601DateFormatter returns nil and every scan falls back to full.
        let sinceDate: Date? = (args?["sinceDate"] as? String).flatMap { raw in
            let fmt = ISO8601DateFormatter()
            fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return fmt.date(from: raw) ?? ISO8601DateFormatter().date(from: raw)
        }
        startScan(limit: limit, sinceDate: sinceDate, sink: events)
        return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        scanCancelled = true
        return nil
    }
}

// MARK: - Scan

private extension AppDelegate {

    /// Enumerates PhotoKit assets and streams raw GPS records to [sink].
    ///
    /// Swift sends [batchSize] photos per 'batch' event, then a terminal 'done'
    /// event. No geocoding is performed — country resolution is the Dart layer's
    /// responsibility (see packages/country_lookup).
    ///
    /// [sinceDate]: when non-nil, only assets created after this date are fetched
    /// — the hook for incremental rescans (see mobile_scan_flow.md §Incremental Scans).
    func startScan(limit: Int, sinceDate: Date?, sink: @escaping FlutterEventSink) {
        let status = PHPhotoLibrary.authorizationStatus()
        guard status == .authorized || status == .limited else {
            DispatchQueue.main.async {
                sink(FlutterError(
                    code: "PERMISSION_DENIED",
                    message: "Photo library access not granted (status \(status.rawValue))",
                    details: nil
                ))
            }
            return
        }

        // Reset for this scan — the previous scan (if any) may have set this
        // via onCancel, and this AppDelegate instance is reused for the
        // app's whole lifetime.
        scanCancelled = false

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
            options.includeHiddenAssets = false
            // fetchLimit stops PhotoKit reading beyond [limit] rows from disk.
            options.fetchLimit = limit

            // Compound predicate adds a date gate for incremental rescans.
            if let sinceDate {
                options.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                    NSPredicate(format: "mediaType = %d", PHAssetMediaType.image.rawValue),
                    NSPredicate(format: "creationDate > %@", sinceDate as CVarArg),
                ])
            } else {
                options.predicate = NSPredicate(
                    format: "mediaType = %d", PHAssetMediaType.image.rawValue
                )
            }

            let assets = PHAsset.fetchAssets(with: options)
            let inspected = assets.count
            var withLocation = 0

            // M183 T1: emit the (already sinceDate-filtered) estimated total
            // up-front so the Dart layer can show determinate progress
            // ("reading N of M memories") instead of an indeterminate spinner.
            DispatchQueue.main.async {
                sink(["type": "started", "estimatedTotal": inspected] as [String: Any])
            }

            // Collect GPS records, flushing in batches to keep memory bounded.
            let batchSize = 50
            let isoFormatter = ISO8601DateFormatter()
            var batch: [[String: Any]] = []

            assets.enumerateObjects { asset, _, stop in
                // The Dart side stopped listening (user backed out of the
                // scan screen, or backgrounded the app mid-scan) — halt the
                // walk immediately instead of reading the rest of a
                // possibly-huge library for a result nothing will receive.
                if self?.scanCancelled == true {
                    stop.pointee = true
                    return
                }

                guard let location = asset.location else { return }
                withLocation += 1

                var record: [String: Any] = [
                    "lat": location.coordinate.latitude,
                    "lng": location.coordinate.longitude,
                    "assetId": asset.localIdentifier,
                ]
                if let capturedAt = asset.creationDate {
                    record["capturedAt"] = isoFormatter.string(from: capturedAt)
                }
                batch.append(record)

                if batch.count >= batchSize {
                    let toSend = batch
                    batch = []
                    DispatchQueue.main.async {
                        sink(["type": "batch", "photos": toSend] as [String: Any])
                    }
                }
            }

            guard self?.scanCancelled != true else { return }

            // Flush remainder and send the terminal done event.
            let remaining = batch
            let finalInspected = inspected
            let finalWithLocation = withLocation

            DispatchQueue.main.async {
                if !remaining.isEmpty {
                    sink(["type": "batch", "photos": remaining] as [String: Any])
                }
                sink([
                    "type": "done",
                    "inspected": finalInspected,
                    "withLocation": finalWithLocation,
                ] as [String: Any])
                sink(FlutterEndOfEventStream)
            }
        }
    }
}
