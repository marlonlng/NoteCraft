import AppKit
import NoteCraftKit
import SwiftUI
import Testing
@testable import NoteCraft

@MainActor
struct MainMenuBuilderTests {
    private let menu = MainMenuBuilder(appDelegate: nil).build(for: NSApplication.shared)

    private func submenu(_ title: String, in menu: NSMenu? = nil) -> NSMenu? {
        (menu ?? self.menu).items.first { $0.title == title }?.submenu
    }

    @Test func followsStandardMenuOrder() {
        #expect(menu.items.map(\.title) == ["NoteCraft", "File", "Edit", "Text", "Format", "View", "Window", "Help"])
        #expect(submenu("Window")?.items.first?.action == #selector(NSWindow.performMiniaturize(_:)))
        #expect(submenu("Help")?.items.first?.keyEquivalent == "?")
    }

    @Test func keepsStandardShortcuts() {
        func shortcut(_ action: Selector) -> (String, NSEvent.ModifierFlags)? {
            var stack = [menu]
            while let current = stack.popLast() {
                for item in current.items {
                    if let submenu = item.submenu {
                        stack.append(submenu)
                    } else if item.action == action, !item.isAlternate {
                        return (item.keyEquivalent, item.keyEquivalentModifierMask)
                    }
                }
            }
            return nil
        }
        #expect(shortcut(#selector(NSDocument.save(_:)))?.0 == "s")
        #expect(shortcut(#selector(NSDocument.runPageLayout(_:)))?.1 == [.command, .shift])
        #expect(shortcut(#selector(EditorWindowController.showCommandPalette(_:)))?.0 == "a")
        #expect(shortcut(#selector(EditorViewController.goToLine(_:)))?.0 == "l")
        #expect(shortcut(#selector(NSSplitViewController.toggleSidebar(_:)))?.1 == [.command, .control])
        #expect(shortcut(#selector(EditorTextView.formatBold(_:)))?.0 == "b")
        #expect(shortcut(#selector(EditorTextView.insertMarkdownLink(_:)))?.0 == "k")
        #expect(shortcut(#selector(EditorViewController.togglePreview(_:)))?.1 == [.command, .option])
    }

    @Test func assignsEveryShortcutOnlyOnce() {
        var seen: [String: String] = [:]
        var duplicates: [String] = []
        var stack = [menu]
        while let current = stack.popLast() {
            for item in current.items {
                if let submenu = item.submenu {
                    stack.append(submenu)
                } else if !item.keyEquivalent.isEmpty, !item.isAlternate {
                    let key = "\(item.keyEquivalentModifierMask.rawValue)-\(item.keyEquivalent)"
                    if let other = seen[key] {
                        duplicates.append("\(other) / \(item.title)")
                    }
                    seen[key] = item.title
                }
            }
        }
        #expect(duplicates.isEmpty, "\(duplicates)")
    }

    @Test func offersMarkdownCommands() throws {
        let format = try #require(submenu("Format"))
        let heading = try #require(submenu(L10n.Menu.heading, in: format))
        #expect(heading.items.map(\.tag) == [0, 1, 2, 3, 4, 5, 6])
        #expect(heading.items.last?.keyEquivalent == "6")
        let table = try #require(submenu(L10n.Menu.table, in: format))
        #expect(table.items.contains { $0.action == #selector(EditorTextView.addMarkdownTableColumn(_:)) })
        #expect(submenu("File")?.items.contains { $0.action == #selector(EditorViewController.exportAsHTML(_:)) } == true)
        #expect(submenu("Edit")?.items.contains { $0.action == #selector(EditorViewController.copyAsFormattedText(_:)) } == true)
    }

    @Test func listsAllEncodingsAndLanguages() throws {
        let file = try #require(submenu("File"))
        let encoding = try #require(submenu(L10n.Menu.encoding, in: file))
        let convert = try #require(submenu(L10n.Menu.convertToEncoding, in: encoding))
        #expect(convert.items.filter { !$0.isSeparatorItem }.count == TextEncoding.allCases.count)
        let text = try #require(submenu("Text"))
        let language = try #require(submenu(L10n.Menu.language, in: text))
        #expect(language.items.filter { !$0.isSeparatorItem }.count == LanguageCatalog.all.count + 1)
    }

    @Test func usesValidTransformationIdentifiers() throws {
        let text = try #require(submenu("Text"))
        var identifiers: [String] = []
        for item in text.items {
            for child in item.submenu?.items ?? [] where child.action == #selector(EditorTextView.performTextTransformation(_:)) {
                identifiers.append(child.representedObject as? String ?? "")
            }
        }
        #expect(Set(identifiers) == Set(TextTransformation.allCases.map(\.rawValue)))
    }

    @Test func usesEllipsisOnlyForCommandsNeedingInput() {
        var titles: [String] = []
        var stack = [menu]
        while let current = stack.popLast() {
            for item in current.items {
                if let submenu = item.submenu {
                    stack.append(submenu)
                } else {
                    titles.append(item.title)
                }
            }
        }
        #expect(titles.contains("Open…"))
        #expect(titles.contains("Go to Line…"))
        #expect(!titles.contains { $0.hasSuffix("...") })
    }
}

@MainActor
struct DisplayNameTests {
    @Test func namesEveryEncoding() {
        for encoding in TextEncoding.allCases {
            #expect(!encoding.displayName.isEmpty)
            #expect(!encoding.shortName.isEmpty)
        }
        #expect(TextEncoding.menuGroups.flatMap { $0 }.count == TextEncoding.allCases.count)
        #expect(TextEncoding.windows1252.displayName == "Western (Windows-1252)")
    }

    @Test func namesLineEndingsLanguagesAndThemes() {
        #expect(LineEnding.crlf.displayName == "CRLF – Windows")
        #expect(LineEnding.cr.shortName == "CR")
        #expect(Language.plainText.displayName == "Plain Text")
        #expect(LanguageCatalog.swift.displayName == "Swift")
        #expect(Set(Theme.all.map(\.displayName)).count == Theme.all.count)
        #expect(Theme(id: "custom", isDark: false, background: "#FFFFFF", text: "#000000", selection: "#CCCCCC", currentLine: "#EEEEEE", lineNumber: "#777777", currentLineNumber: "#000000", invisibles: "#CCCCCC", matchHighlight: "#FFFF00", tokens: [:]).displayName == "custom")
    }

    @Test func describesErrors() {
        let lossy = TextEncodingError.unrepresentableCharacter(character: "€", line: 2, column: 5, encoding: .isoLatin1)
        #expect(lossy.errorDescription == "The character “€” in line 2, column 5 can’t be saved in the ISO 8859-1 encoding.")
        #expect(lossy.recoverySuggestion == L10n.Alert.unrepresentableRecovery)
        #expect(TextEncodingError.unrepresentableCharacter(character: nil, line: 1, column: 1, encoding: .macRoman).errorDescription?.contains("Mac OS Roman") == true)
        #expect(TextEncodingError.undecodable(encoding: .utf8).errorDescription == L10n.Alert.undecodable(encoding: "UTF-8"))
        #expect(TextEncodingError.undecodable(encoding: .utf8).recoverySuggestion == L10n.Alert.undecodableRecovery)
        #expect(TextEncodingError.binaryContent.errorDescription == L10n.Alert.binaryFileTitle)
        #expect(TextEncodingError.binaryContent.recoverySuggestion == L10n.Alert.binaryFileMessage)
        #expect(TextTransformationError.invalidBase64.errorDescription == L10n.Alert.invalidBase64)
        #expect(TextTransformationError.invalidPercentEncoding.errorDescription == L10n.Alert.invalidPercentEncoding)
        #expect(TextTransformationError.invalidJSON(line: 3, column: 4).errorDescription == "Invalid JSON in line 3, column 4.")
        #expect(SearchQueryError.emptyQuery.errorDescription == nil)
        #expect(SearchQueryError.invalidRegularExpression(pattern: "(").errorDescription == L10n.Find.invalidRegularExpression)
    }

    @Test func formatsCountedTexts() {
        #expect(L10n.Find.matchStatus(current: nil, total: 1) == "1 match")
        #expect(L10n.Find.matchStatus(current: 2, total: 5) == "2 of 5")
        #expect(L10n.Find.replacedStatus(1) == "Replaced 1 match")
        #expect(L10n.FileSearch.summary(matches: 1, files: 1) == "1 match in 1 file")
        #expect(L10n.FileSearch.summary(matches: 4, files: 2) == "4 matches in 2 files")
        #expect(L10n.StatusBar.indentation(Indentation(usesTabs: true, width: 4)) == "Tabs: 4")
        #expect(L10n.Settings.megabytes(5) == "5 MB")
        #expect(L10n.Settings.points(13) == "13 pt")
        #expect(L10n.GoToLine.hint(lineCount: 3) == "The document has 3 lines.")
        #expect(L10n.FileSearch.lineLabel(7) == "Line 7")
        #expect(L10n.Transformation.title(for: .camelCase) == "camelCase")
    }
}

@MainActor
struct SupportTests {
    @Test func persistsSettingsAndPostsNotifications() async throws {
        let defaults = TestSupport.makeDefaults()
        let store = SettingsStore(defaults: defaults)
        #expect(defaults.bool(forKey: SettingsStore.quitAlwaysKeepsWindowsKey))
        var notified = 0
        let observer = NotificationCenter.default.addObserver(forName: .editorSettingsDidChange, object: store, queue: nil) { _ in
            notified += 1
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        store.update(\.fontSize, to: 99)
        store.update(\.restoresSession, to: false)
        store.update(\.restoresSession, to: false)
        #expect(store.settings.fontSize == EditorSettings.fontSizeRange.upperBound)
        #expect(notified == 2)
        #expect(!defaults.bool(forKey: SettingsStore.quitAlwaysKeepsWindowsKey))
        let reloaded = SettingsStore(defaults: defaults)
        #expect(reloaded.settings == store.settings)
    }

    @Test func convertsColorsAndFonts() {
        let color = HexColor(red: 1, green: 0, blue: 0).nsColor.usingColorSpace(.sRGB)
        #expect(color?.redComponent == 1)
        _ = HexColor(red: 0, green: 0, blue: 1).color
        var settings = EditorSettings()
        #expect(settings.editorFont().isFixedPitch)
        settings.fontName = "Menlo"
        #expect(settings.editorFont(scale: 2).pointSize == 26)
        settings.fontName = "Font That Does Not Exist"
        #expect(settings.editorFont().isFixedPitch)
        let dark = NSAppearance(named: .darkAqua)!
        #expect(dark.isDark)
        #expect(!NSAppearance(named: .aqua)!.isDark)
        #expect(settings.resolvedTheme(for: dark, increasesContrast: false) == .graphite)
        #expect(settings.resolvedTheme(for: dark, increasesContrast: true) == .highContrastDark)
        #expect(settings.resolvedTheme(for: NSAppearance(named: .aqua)!, increasesContrast: true) == .highContrastLight)
        #expect(MonospacedFonts.familyNames.contains("Menlo"))
    }

    @Test func readsAndWritesFindPasteboard() {
        let pasteboard = FindPasteboard(pasteboard: TestSupport.makePasteboard())
        #expect(pasteboard.string == nil)
        pasteboard.string = "needle"
        #expect(pasteboard.string == "needle")
        pasteboard.string = nil
        #expect(pasteboard.string == nil)
    }

    @Test func holdsWeakReferences() {
        var object: NSObject? = NSObject()
        let reference = WeakReference(object!)
        #expect(reference.object != nil)
        object = nil
        #expect(reference.object == nil)
    }
}

@MainActor
struct WindowTests {
    @Test func configuresToolbarAndSubtitle() throws {
        let fixture = try TestSupport.makeEditor("x")
        defer { fixture.close() }
        let controller = fixture.windowController
        let toolbar = try #require(controller.window?.toolbar)
        #expect(controller.toolbarDefaultItemIdentifiers(toolbar).contains(.find))
        #expect(controller.toolbarAllowedItemIdentifiers(toolbar).contains(.print))
        let find = controller.toolbar(toolbar, itemForItemIdentifier: .find, willBeInsertedIntoToolbar: true)
        #expect(find?.label == L10n.Accessibility.toolbarFind)
        let palette = controller.toolbar(toolbar, itemForItemIdentifier: .commandPalette, willBeInsertedIntoToolbar: true)
        #expect(palette?.action == #selector(EditorWindowController.showCommandPalette(_:)))
        let share = try #require(controller.toolbar(toolbar, itemForItemIdentifier: .share, willBeInsertedIntoToolbar: true) as? NSSharingServicePickerToolbarItem)
        #expect(controller.items(for: share).first as? String == "x")
        #expect(controller.toolbar(toolbar, itemForItemIdentifier: .space, willBeInsertedIntoToolbar: true) == nil)

        #expect(controller.window?.subtitle == "")
        fixture.document.fileURL = URL(fileURLWithPath: "/tmp/project/file.txt")
        #expect(controller.window?.subtitle == "/tmp/project")
        #expect((controller.items(for: share).first as? URL)?.lastPathComponent == "file.txt")
    }

    @Test func showsSidebarSectionsAndSyncsVisibility() throws {
        let first = try TestSupport.makeEditor("a")
        let second = try TestSupport.makeEditor("b")
        defer {
            first.close()
            second.close()
        }
        let split = first.windowController.splitController
        let wasVisible = split.isSidebarVisible
        split.showSidebar(section: .search)
        #expect(first.workspace.selectedSection == .search)
        #expect(split.isSidebarVisible)
        TestSupport.spinRunLoop()
        #expect(second.windowController.splitController.isSidebarVisible)
        split.toggleSidebar(nil)
        TestSupport.spinRunLoop(0.5)
        UserDefaults.standard.set(wasVisible, forKey: EditorSplitViewController.sidebarVisibilityKey)
    }

    @Test func readsSidebarVisibilityFromLaunchArguments() {
        let defaults = TestSupport.makeDefaults()
        let key = EditorSplitViewController.sidebarVisibilityKey
        #expect(EditorSplitViewController.showsSidebar(in: defaults, hasFolder: true))
        #expect(!EditorSplitViewController.showsSidebar(in: defaults, hasFolder: false))
        defaults.set("NO", forKey: key)
        #expect(!EditorSplitViewController.showsSidebar(in: defaults, hasFolder: true))
        defaults.set("YES", forKey: key)
        #expect(EditorSplitViewController.showsSidebar(in: defaults, hasFolder: false))
        defaults.set(false, forKey: key)
        #expect(!EditorSplitViewController.showsSidebar(in: defaults, hasFolder: true))
    }

    @Test func prefillsFileSearchFromSelection() throws {
        let fixture = try TestSupport.makeEditor("needle in haystack")
        defer { fixture.close() }
        fixture.textView.setSelectedRange(NSRange(location: 0, length: 6))
        fixture.windowController.showFileSearch(nil)
        #expect(fixture.workspace.fileSearch.queryText == "needle")
        #expect(fixture.workspace.fileSearch.focusRequest == 1)
        #expect(fixture.workspace.selectedSection == .search)
    }

    @Test func presentsPalettesOverWindow() throws {
        let fixture = try TestSupport.makeEditor("x")
        defer { fixture.close() }
        let window = try #require(fixture.windowController.window)
        window.orderFront(nil)
        fixture.windowController.showCommandPalette(nil)
        #expect(window.childWindows?.isEmpty == false)
        window.childWindows?.forEach { ($0 as? CommandPalettePanel)?.dismiss() }

        fixture.windowController.openQuickly(nil)
        TestSupport.spinRunLoop()
        window.attachedSheet.map { window.endSheet($0) }

        let folder = try TestSupport.makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        fixture.workspace.openFolder(folder, storesBookmark: false)
        fixture.windowController.openQuickly(nil)
        #expect(window.childWindows?.contains { $0 is CommandPalettePanel } == true)
        window.childWindows?.forEach { ($0 as? CommandPalettePanel)?.dismiss() }
    }

    @Test func createsSettingsWindowWithRememberedPane() {
        let defaults = TestSupport.makeDefaults()
        defaults.set(2, forKey: SettingsWindowController.selectedPaneKey)
        let settings = SettingsWindowController(store: TestSupport.makeSettingsStore(), defaults: defaults)
        #expect(settings.tabViewController.tabViewItems.map(\.label) == [L10n.Settings.general, L10n.Settings.editor, L10n.Settings.themes, L10n.Settings.files, L10n.Settings.markdown])
        #expect(settings.tabViewController.selectedTabViewItemIndex == 2)
        settings.tabViewController.selectedTabViewItemIndex = 1
        #expect(defaults.integer(forKey: SettingsWindowController.selectedPaneKey) == 1)
    }

    @Test func providesShareItemsAndAppActions() throws {
        let delegate = AppDelegate()
        #expect(delegate.isRunningTests)
        #expect(!delegate.applicationShouldOpenUntitledFile(NSApp))
        #expect(delegate.applicationSupportsSecureRestorableState(NSApp))
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Teilen", action: nil, keyEquivalent: ""))
        menu.items[0].identifier = MainMenuBuilder.shareItemIdentifier
        delegate.menuNeedsUpdate(menu)
        #expect(menu.items.first?.title == L10n.Menu.share)
        delegate.menuNeedsUpdate(NSMenu())
        _ = delegate.currentShareItems()
    }
}

@MainActor
struct ICloudFolderTests {
    @Test func createsTheDocumentsFolderOnce() throws {
        let container = try TestSupport.makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: container) }
        let documents = try #require(ICloudFolder.createDocumentsFolder(in: container))
        #expect(documents.lastPathComponent == "Documents")
        var isDirectory: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: documents.path, isDirectory: &isDirectory) && isDirectory.boolValue)
        #expect(ICloudFolder.createDocumentsFolder(in: container) == documents)
    }

    @Test func reportsAFolderThatCannotBeCreated() throws {
        let folder = try TestSupport.makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("container")
        try Data().write(to: file)
        #expect(ICloudFolder.createDocumentsFolder(in: file) == nil)
    }

    @Test func keepsTheNewDocumentAtLaunch() {
        let defaults = TestSupport.makeDefaults()
        ICloudFolder.registerDefaults(in: defaults)
        #expect(defaults.object(forKey: ICloudFolder.openPanelAtLaunchKey) as? Bool == false)
        defaults.set(true, forKey: ICloudFolder.openPanelAtLaunchKey)
        ICloudFolder.registerDefaults(in: defaults)
        #expect(defaults.bool(forKey: ICloudFolder.openPanelAtLaunchKey))
    }

    @Test func showsTheContainerAsANoteCraftFolder() throws {
        let containers = try #require(Bundle.main.object(forInfoDictionaryKey: "NSUbiquitousContainers") as? [String: [String: Any]])
        #expect(Array(containers.keys) == ["iCloud.com.marlonlange.NoteCraft"])
        let container = try #require(containers.values.first)
        #expect(container["NSUbiquitousContainerIsDocumentScopePublic"] as? Bool == true)
        #expect(container["NSUbiquitousContainerName"] as? String == "NoteCraft")
    }
}

@MainActor
struct ReviewPromptTests {
    private func makeDueTracker() -> ReviewTracker {
        let tracker = ReviewTracker(defaults: TestSupport.makeDefaults(), version: "9.9")
        let start = Date().addingTimeInterval(-10 * 86_400)
        for day in 0..<5 {
            tracker.recordUse(on: start.addingTimeInterval(Double(day) * 86_400))
        }
        return tracker
    }

    @Test func asksOnceAfterASavedDocumentClosed() async {
        let prompt = ReviewPrompt(tracker: makeDueTracker())
        prompt.delay = .zero
        let controller = NSViewController()
        var asked: [NSViewController] = []
        prompt.quietController = { controller }
        prompt.request = { asked.append($0) }
        prompt.documentDidClose(wasSaved: false)
        await prompt.waitUntilFinished()
        #expect(asked.isEmpty)
        prompt.documentDidClose(wasSaved: true)
        await prompt.waitUntilFinished()
        #expect(asked.count == 1 && asked.first === controller)
        prompt.documentDidClose(wasSaved: true)
        await prompt.waitUntilFinished()
        #expect(asked.count == 1)
    }

    @Test func waitsForAQuietMoment() {
        let prompt = ReviewPrompt(tracker: makeDueTracker())
        var asked = 0
        prompt.quietController = { nil }
        prompt.request = { _ in asked += 1 }
        prompt.requestIfQuiet()
        #expect(asked == 0)
        #expect(prompt.tracker.isDue())
    }

    @Test func offersRatingInTheHelpMenu() throws {
        let delegate = AppDelegate()
        let menu = MainMenuBuilder(appDelegate: delegate).build()
        let help = try #require(menu.items.last?.submenu)
        let rate = try #require(help.items.first { $0.action == #selector(AppDelegate.rateApp(_:)) })
        #expect(rate.title == L10n.Menu.rateApp)
        #expect(help.items[help.index(of: rate) - 1].isSeparatorItem)
    }
}
