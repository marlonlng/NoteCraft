import AppKit
import NoteCraftKit
import StoreKit

/// Asks for an App Store rating in a quiet moment: about two seconds after a saved document was closed, while the app
/// is in front and no sheet, dialog or command palette is open. There is no question of its own before the system dialog.
@MainActor
final class ReviewPrompt {
    static let shared = ReviewPrompt(tracker: ReviewTracker(version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""))

    let tracker: ReviewTracker
    var delay: Duration = .seconds(2)
    var request: @MainActor (NSViewController) -> Void = { AppStore.requestReview(in: $0) }
    /// The view controller to ask in, or `nil` when the moment isn't quiet.
    var quietController: @MainActor () -> NSViewController? = ReviewPrompt.frontController
    private var pending: Task<Void, Never>?

    init(tracker: ReviewTracker) {
        self.tracker = tracker
    }

    func recordUse() {
        tracker.recordUse()
    }

    /// Asks after a short pause when a saved document closed; closing another document restarts the pause.
    func documentDidClose(wasSaved: Bool) {
        guard wasSaved, tracker.isDue() else { return }
        pending?.cancel()
        pending = Task { [weak self] in
            guard let delay = self?.delay else { return }
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.requestIfQuiet()
        }
    }

    /// Waits until a scheduled request has run.
    func waitUntilFinished() async {
        await pending?.value
    }

    func requestIfQuiet() {
        guard tracker.isDue(), let controller = quietController() else { return }
        tracker.recordRequest()
        request(controller)
    }

    /// The content of the key document window while the app is in front and nothing else asks for attention.
    static func frontController() -> NSViewController? {
        let application = NSApplication.shared
        guard !EditorWindowController.isTerminating, application.isActive, application.modalWindow == nil,
              let window = application.keyWindow, !(window is NSPanel),
              application.windows.allSatisfy({ $0.attachedSheet == nil && !($0 is CommandPalettePanel && $0.isVisible) }) else { return nil }
        return window.contentViewController
    }
}
