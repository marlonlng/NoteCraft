import AppKit
import NoteCraftKit

/// Colors the syntax of a text view. Tokenizing runs in the background; the colors go only onto the text on screen
/// and a screen above and below, and further text gets them as it scrolls into view, so large files stay responsive.
@MainActor
final class SyntaxHighlightController {
    private let textStorage: NSTextStorage
    private weak var layoutManager: NSLayoutManager?
    private var task: Task<Void, Never>?
    private var generation = 0
    private var tokens: [SyntaxToken] = []
    private var tokensMatchText = true
    private var colors: [TokenKind: NSColor] = [:]
    /// The characters that may carry token colors; everything else is colored when it comes into view.
    private(set) var coloredCharacters = IndexSet()

    var language: Language = .plainText {
        didSet {
            if language != oldValue {
                schedule(after: .zero)
            }
        }
    }

    var isEnabled = true {
        didSet {
            if isEnabled != oldValue {
                schedule(after: .zero)
            }
        }
    }

    var theme: Theme = .paper {
        didSet {
            colors = Dictionary(uniqueKeysWithValues: TokenKind.allCases.map { ($0, theme.color(for: $0).nsColor) })
            recolor()
        }
    }

    init(textStorage: NSTextStorage, layoutManager: NSLayoutManager) {
        self.textStorage = textStorage
        self.layoutManager = layoutManager
        colors = Dictionary(uniqueKeysWithValues: TokenKind.allCases.map { ($0, theme.color(for: $0).nsColor) })
    }

    /// Moves the colored characters with an edit and re-highlights shortly after, coalescing rapid edits.
    ///
    /// The layout manager moves existing colors with the text and leaves inserted text uncolored. Until the new tokens
    /// arrive, no further text is colored, because the old tokens no longer match it.
    func textDidChange(in editedRange: NSRange, changeInLength delta: Int) {
        let oldLength = editedRange.length - delta
        coloredCharacters.remove(integersIn: editedRange.location..<(editedRange.location + max(oldLength, 0)))
        coloredCharacters.shift(startingAt: editedRange.location + max(oldLength, 0), by: delta)
        tokensMatchText = false
        schedule(after: .milliseconds(150))
    }

    /// Tokenizes the current text in the background and applies the colors when the text is still unchanged.
    func schedule(after delay: Duration) {
        task?.cancel()
        generation += 1
        let currentGeneration = generation
        guard isEnabled, language.id != Language.plainText.id,
              let highlighter = SyntaxHighlighterCache.shared.highlighter(for: language) else {
            tokens = []
            tokensMatchText = true
            recolor()
            return
        }
        let text = String(textStorage.string)
        task = Task { [weak self] in
            if delay > .zero {
                try? await Task.sleep(for: delay)
            }
            guard !Task.isCancelled else { return }
            let result = await Task.detached(priority: .userInitiated) {
                highlighter.tokens(in: text)
            }.value
            guard let self, !Task.isCancelled, self.generation == currentGeneration else { return }
            self.tokens = result
            self.tokensMatchText = true
            self.recolor()
        }
    }

    /// Waits until the scheduled highlighting pass has finished.
    func waitUntilFinished() async {
        await task?.value
    }

    var appliedTokens: [SyntaxToken] {
        tokens
    }

    /// Removes every token color and colors the text in view again.
    private func recolor() {
        if let layoutManager {
            let length = textStorage.length
            for range in coloredCharacters.rangeView where range.lowerBound < length {
                let clamped = NSRange(location: range.lowerBound, length: min(range.upperBound, length) - range.lowerBound)
                layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: clamped)
            }
        }
        coloredCharacters = IndexSet()
        colorVisibleText()
    }

    /// Colors the tokens on screen and a screen above and below that have no color yet.
    func colorVisibleText() {
        guard let layoutManager, tokensMatchText, !tokens.isEmpty, let visible = visibleCharacterRange,
              let wanted = Range(visible) else { return }
        let missing = IndexSet(integersIn: wanted).subtracting(coloredCharacters)
        guard !missing.isEmpty else { return }
        let length = textStorage.length
        for gap in missing.rangeView {
            let gapRange = NSRange(gap)
            var index = firstToken(endingAfter: gap.lowerBound)
            while index < tokens.count, tokens[index].range.location < gap.upperBound {
                let token = tokens[index]
                let part = NSIntersectionRange(token.range, gapRange)
                if part.length > 0, NSMaxRange(token.range) <= length, let color = colors[token.kind] {
                    layoutManager.addTemporaryAttribute(.foregroundColor, value: color, forCharacterRange: part)
                }
                index += 1
            }
        }
        coloredCharacters.formUnion(missing)
    }

    /// The index of the first token that ends after `location`; tokens are sorted and do not overlap.
    private func firstToken(endingAfter location: Int) -> Int {
        var lower = 0
        var upper = tokens.count
        while lower < upper {
            let middle = (lower + upper) / 2
            if NSMaxRange(tokens[middle].range) <= location {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }

    /// The characters in the visible part of the text view and one screen above and below it.
    private var visibleCharacterRange: NSRange? {
        guard let layoutManager, let textView = layoutManager.firstTextView, let container = textView.textContainer else { return nil }
        let visible = textView.visibleRect
        guard visible.height > 0 else { return nil }
        let origin = textView.textContainerOrigin
        let rect = NSRect(x: 0, y: visible.minY - visible.height - origin.y, width: container.size.width, height: visible.height * 3)
        let glyphs = layoutManager.glyphRange(forBoundingRect: rect, in: container)
        let characters = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        return NSIntersectionRange(characters, NSRange(location: 0, length: textStorage.length))
    }
}
