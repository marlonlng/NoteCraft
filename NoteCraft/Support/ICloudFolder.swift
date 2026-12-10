import Foundation

/// The NoteCraft folder in iCloud Drive. iCloud Drive shows the app's container as that folder once its
/// `Documents` folder exists; on iPhone and iPad it appears in the Files app.
enum ICloudFolder {
    /// The user default that makes AppKit show an open panel for iCloud instead of a new document at launch.
    static let openPanelAtLaunchKey = "NSShowAppCentricOpenPanelInsteadOfUntitledFile"

    /// Keeps the new empty document at launch that NoteCraft opened before it used iCloud.
    static func registerDefaults(in defaults: UserDefaults = .standard) {
        defaults.register(defaults: [openPanelAtLaunchKey: false])
    }

    /// Creates the folder in the background; does nothing when iCloud Drive is off or the build has no iCloud access.
    static func prepare() {
        Task.detached(priority: .utility) {
            guard let container = FileManager.default.url(forUbiquityContainerIdentifier: nil) else { return }
            createDocumentsFolder(in: container)
        }
    }

    /// Creates the `Documents` folder inside `container` unless it exists and returns it, or `nil` when that fails.
    @discardableResult
    static func createDocumentsFolder(in container: URL, fileManager: FileManager = .default) -> URL? {
        let documents = container.appendingPathComponent("Documents", isDirectory: true)
        do {
            try fileManager.createDirectory(at: documents, withIntermediateDirectories: true)
            return documents
        } catch {
            return nil
        }
    }
}
