import Foundation
import Observation
import Sparkle

/// Sparkle 2, fed by the `appcast.xml` attached to the latest GitHub release (written by scripts/release.sh).
/// Checks on its own once a day; "Check for Updates" in Settings asks now.
@MainActor
@Observable
final class Updater {
    private(set) var canCheckForUpdates = false
    /// True from a click on "Check for Updates" until the appcast answers (update found, none, or error).
    private(set) var isChecking = false
    @ObservationIgnored private let controller: SPUStandardUpdaterController?
    @ObservationIgnored private let delegate = CheckDelegate()
    @ObservationIgnored private var observation: NSKeyValueObservation?
    @ObservationIgnored private let isQA: Bool

    /// "0.1.0", or nil outside an app bundle (`swift run`).
    static var version: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    /// `enabled` is false in QA runs (fixture, preview window) and outside a bundle with a feed.
    /// QA runs still draw the button as enabled, like the shipped app, and clicking it plays the
    /// loading state without calling anything.
    init(enabled: Bool) {
        isQA = !enabled
        guard enabled, Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil else {
            controller = nil
            canCheckForUpdates = !enabled
            return
        }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: delegate, userDriverDelegate: nil)
        self.controller = controller
        delegate.onCheckEnded = { [weak self] in self?.isChecking = false }
        observation = controller.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] updater, _ in
            let can = updater.canCheckForUpdates
            Task { @MainActor in self?.canCheckForUpdates = can }
        }
    }

    func checkForUpdates() {
        guard !isChecking else { return }
        if let controller {
            isChecking = true
            controller.checkForUpdates(nil)
        } else if isQA {
            isChecking = true
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(1.5))
                self?.isChecking = false
            }
        }
    }

    /// QA (RUNWAY_SCENARIO=checkingUpdates): holds the loading state so it can be captured.
    func simulateChecking() {
        if isQA { isChecking = true }
    }
}

/// Every way a check can end calls `onCheckEnded`; the cycle callback is the backstop.
@MainActor
private final class CheckDelegate: NSObject, SPUUpdaterDelegate {
    var onCheckEnded: () -> Void = {}

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) { onCheckEnded() }
    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) { onCheckEnded() }
    func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) { onCheckEnded() }
    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        onCheckEnded()
    }
}
