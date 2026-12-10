import Foundation

/// How a Markdown document is shown. The preview button goes through the layouts in this order.
public enum MarkdownLayout: String, CaseIterable, Sendable {
    case editorAndPreview
    case previewOnly
    case editorOnly

    /// The layout after this one; without room for editor and preview side by side the button switches between the two.
    public func next(allowsSideBySide: Bool = true) -> MarkdownLayout {
        switch self {
        case .editorAndPreview: .previewOnly
        case .previewOnly: .editorOnly
        case .editorOnly: allowsSideBySide ? .editorAndPreview : .previewOnly
        }
    }

    public var showsEditor: Bool {
        self != .previewOnly
    }

    public var showsPreview: Bool {
        self != .editorOnly
    }
}
