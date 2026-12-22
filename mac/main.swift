// Language Shortcuts for macOS.
// Select text, press the shortcut, and the text is re-typed as if the other keyboard had been active.
import AppKit
import Carbon.HIToolbox

// MARK: - Keyboards

struct Keyboard {
    let source: TISInputSource
    let id: String
    let name: String
    let layout: Data

    init?(_ source: TISInputSource) {
        func property<T: AnyObject>(_ key: CFString, _ type: T.Type) -> T? {
            guard let p = TISGetInputSourceProperty(source, key) else { return nil }
            return Unmanaged<T>.fromOpaque(p).takeUnretainedValue()
        }
        // Input methods such as Pinyin have no key table, so they are not usable here.
        guard let data = property(kTISPropertyUnicodeKeyLayoutData, NSData.self),
              let id = property(kTISPropertyInputSourceID, NSString.self),
              let name = property(kTISPropertyLocalizedName, NSString.self) else { return nil }
        self.source = source
        self.id = id as String
        self.name = name as String
        self.layout = data as Data
    }

    static func list(all: Bool = false) -> [Keyboard] {
        let filter = [kTISPropertyInputSourceType as String: kTISTypeKeyboardLayout as String] as CFDictionary
        guard let sources = TISCreateInputSourceList(filter, all)?.takeRetainedValue() as? [TISInputSource] else { return [] }
        return sources.compactMap { Keyboard($0) }
    }

    static var current: Keyboard? {
        TISCopyCurrentKeyboardLayoutInputSource().flatMap { Keyboard($0.takeRetainedValue()) }
    }

    // modifiers: Carbon flags such as shiftKey
    func character(_ key: Int, _ modifiers: Int) -> String? {
        layout.withUnsafeBytes { raw -> String? in
            guard let table = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            var dead: UInt32 = 0
            var length = 0
            var chars = [UniChar](repeating: 0, count: 8)
            let status = UCKeyTranslate(table, UInt16(key), UInt16(kUCKeyActionDown), UInt32((modifiers >> 8) & 0xFF),
                                        UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask),
                                        &dead, chars.count, &length, &chars)
            guard status == noErr, length > 0, chars[0] > 0x20, chars[0] != 0x7F else { return nil }
            return String(utf16CodeUnits: chars, count: length)
        }
    }

    // The key that types this letter while Command is down. It is different on layouts such as Dvorak.
    func commandKey(_ letter: String, fallback: Int) -> CGKeyCode {
        CGKeyCode(typingKeys.first { character($0, cmdKey) == letter } ?? fallback)
    }
}

// Key codes 0-50 without Return (36), Tab (48) and Space (49).
let typingKeys = (0...50).filter { ![36, 48, 49].contains($0) }

// MARK: - Conversion

struct LayoutPair {
    private var aToB: [String: String] = [:]
    private var bToA: [String: String] = [:]
    private var inA = Set<String>()
    private var inB = Set<String>()

    init(_ a: Keyboard, _ b: Keyboard) {
        // Order matters: when one character is on two keys, the plain key wins.
        for modifiers in [0, shiftKey, optionKey, optionKey | shiftKey] {
            for key in typingKeys {
                let ca = a.character(key, modifiers), cb = b.character(key, modifiers)
                if let ca = ca { inA.insert(ca) }
                if let cb = cb { inB.insert(cb) }
                guard let x = ca, let y = cb else { continue }
                if aToB[x] == nil { aToB[x] = y }
                if bToA[y] == nil { bToA[y] = x }
            }
        }
    }

    // Uses the characters that only one of the two layouts can type. Nil means the text does not tell.
    func isFromA(_ text: String) -> Bool? {
        var a = 0, b = 0
        for scalar in text.unicodeScalars {
            let s = String(scalar)
            if inA.contains(s) && !inB.contains(s) { a += 1 }
            if inB.contains(s) && !inA.contains(s) { b += 1 }
        }
        return a == b ? nil : a > b
    }

    func convert(_ text: String, fromA: Bool) -> String {
        let map = fromA ? aToB : bToA
        // Scalars, not Characters: a Thai vowel or tone mark is its own key press.
        let input = Array(text.unicodeScalars)
        var result = ""
        var i = 0
        outer: while i < input.count {
            // Some keys type more than one character (Arabic lam-alef), so try the longest match first.
            for length in stride(from: min(3, input.count - i), to: 0, by: -1) {
                var part = String.UnicodeScalarView()
                part.append(contentsOf: input[i..<i + length])
                if let hit = map[String(part)] {
                    result += hit
                    i += length
                    continue outer
                }
            }
            result.unicodeScalars.append(input[i])
            i += 1
        }
        return result
    }
}

// MARK: - Settings

struct Shortcut {
    var key: Int
    var modifiers: Int // Carbon flags

    static let standard = Shortcut(key: kVK_Space, modifiers: cmdKey | shiftKey)

    var problem: String? {
        if modifiers & (cmdKey | controlKey | optionKey) == 0 { return "Use 2 or more keys. Include Command, Control or Option." }
        if modifiers == cmdKey && [kVK_ANSI_C, kVK_ANSI_V, kVK_ANSI_Q].contains(key) { return "This shortcut is reserved. Choose a different one." }
        return nil
    }

    var text: String {
        var s = ""
        if modifiers & controlKey != 0 { s += "⌃ " }
        if modifiers & optionKey != 0 { s += "⌥ " }
        if modifiers & shiftKey != 0 { s += "⇧ " }
        if modifiers & cmdKey != 0 { s += "⌘ " }
        let special = [kVK_Space: "Space", kVK_Return: "Return", kVK_Tab: "Tab", kVK_Delete: "Delete", kVK_Escape: "Esc",
                       kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
                       kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
                       kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12"]
        if let name = special[key] { return s + name }
        let latin = TISCopyCurrentASCIICapableKeyboardLayoutInputSource().flatMap { Keyboard($0.takeRetainedValue()) }
        return s + (latin?.character(key, 0)?.uppercased() ?? "Key \(key)")
    }
}

final class Settings {
    private let store = UserDefaults.standard

    var shortcut: Shortcut {
        get {
            guard store.object(forKey: "key") != nil else { return .standard }
            let s = Shortcut(key: store.integer(forKey: "key"), modifiers: store.integer(forKey: "modifiers"))
            return s.problem == nil ? s : .standard
        }
        set { store.set(newValue.key, forKey: "key"); store.set(newValue.modifiers, forKey: "modifiers") }
    }
    var first: String { get { store.string(forKey: "first") ?? "" } set { store.set(newValue, forKey: "first") } }
    var second: String { get { store.string(forKey: "second") ?? "" } set { store.set(newValue, forKey: "second") } }
    var switchKeyboard: Bool {
        get { store.object(forKey: "switchKeyboard") as? Bool ?? true }
        set { store.set(newValue, forKey: "switchKeyboard") }
    }

    // Finds the two chosen keyboards. Falls back to the first two different ones.
    func pick() -> (Keyboard, Keyboard)? {
        let all = Keyboard.list()
        let savedSecond = all.first { $0.id == second }
        guard let a = all.first(where: { $0.id == first }) ?? all.first(where: { $0.id != savedSecond?.id }),
              let b = (savedSecond?.id == a.id ? nil : savedSecond) ?? all.first(where: { $0.id != a.id }) else { return nil }
        return (a, b)
    }
}

// MARK: - The work

enum Converter {
    // A terminal cannot replace selected text.
    static let terminals: Set<String> = ["com.apple.Terminal", "com.googlecode.iterm2"]

    static func run(_ a: Keyboard, _ b: Keyboard, switchKeyboard: Bool) {
        let app = NSWorkspace.shared.frontmostApplication
        if let id = app?.bundleIdentifier, terminals.contains(id) { return }
        guard let active = Keyboard.current else { return }

        waitForRelease()

        let board = NSPasteboard.general
        let saved = save(board)
        let before = board.changeCount
        press(active.commandKey("c", fallback: kVK_ANSI_C))
        guard wait(milliseconds: 800, until: { board.changeCount != before }) else { return } // nothing is selected
        usleep(50_000)

        var ours = board.changeCount
        defer {
            // Do not overwrite something that the user copied in the meantime.
            if board.changeCount == ours { restore(board, saved) }
        }
        guard let text = board.string(forType: .string), !text.isEmpty else { return }

        let pair = LayoutPair(a, b)
        let fromA = pair.isFromA(text) ?? (active.id != b.id)
        let converted = pair.convert(text, fromA: fromA)
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app?.processIdentifier else { return }

        if converted != text {
            board.clearContents()
            board.setString(converted, forType: .string)
            // Clipboard history apps ignore items with this mark.
            board.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
            ours = board.changeCount
            press(active.commandKey("v", fallback: kVK_ANSI_V))
            usleep(500_000) // give slow apps time to read the clipboard
        }
        if switchKeyboard { TISSelectInputSource((fromA ? b : a).source) }
    }

    private static func press(_ key: CGKeyCode) {
        let source = CGEventSource(stateID: .combinedSessionState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
            usleep(10_000)
        }
    }

    private static func waitForRelease() {
        let mask: CGEventFlags = [.maskCommand, .maskShift, .maskControl, .maskAlternate]
        _ = wait(milliseconds: 1000) {
            CGEventSource.flagsState(.combinedSessionState).intersection(mask).isEmpty
        }
    }

    private static func wait(milliseconds: Int, until done: () -> Bool) -> Bool {
        for _ in 0..<(milliseconds / 10) {
            if done() { return true }
            usleep(10_000)
        }
        return done()
    }

    private static func save(_ board: NSPasteboard) -> [NSPasteboardItem] {
        (board.pasteboardItems ?? []).map { old in
            let copy = NSPasteboardItem()
            for type in old.types { if let data = old.data(forType: type) { copy.setData(data, forType: type) } }
            return copy
        }
    }

    private static func restore(_ board: NSPasteboard, _ items: [NSPasteboardItem]) {
        board.clearContents()
        if !items.isEmpty { board.writeObjects(items) }
    }
}

// MARK: - Start at login

enum LoginItem {
    static let label = "io.github.spaghettimafia2k.language-shortcuts"
    static let file = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/LaunchAgents/\(label).plist")

    static func install() throws {
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": ["/usr/bin/open", "-g", Bundle.main.bundlePath, "--args", "--background"],
            "RunAtLoad": true,
        ]
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: file)
    }

    static func remove() { try? FileManager.default.removeItem(at: file) }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let settings = Settings()
    var statusItem: NSStatusItem!
    var hotKey: EventHotKeyRef?
    var window: NSWindow?
    var monitor: Any?
    var recorded = Shortcut.standard
    let recordButton = NSButton(title: "", target: nil, action: nil)
    let first = NSPopUpButton(), second = NSPopUpButton()
    let switchBox = NSButton(checkboxWithTitle: "Also switch the active keyboard after a conversion", target: nil, action: nil)
    let status = NSTextField(wrappingLabelWithString: "")
    var keyboards: [Keyboard] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard Bundle.main.bundlePath.hasPrefix("/Applications/")
                || Bundle.main.bundlePath.hasPrefix(NSHomeDirectory() + "/Applications/") else {
            alert("Move the app first", "Drag Language Shortcuts into the Applications folder. Then open it from there.")
            NSApp.terminate(nil)
            return
        }
        do { try LoginItem.install() } catch { alert("Start at login is off", error.localizedDescription) }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "A⇄ก"
        let menu = NSMenu()
        for (title, action) in [("Settings…", #selector(showSettings)), ("Uninstall…", #selector(uninstall)), ("Quit", #selector(quit))] {
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
        statusItem.menu = menu

        installHandler()
        let ok = register(settings.shortcut)

        // macOS shows its own dialog the first time and links to the correct settings page.
        let trusted = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        if !CommandLine.arguments.contains("--background") || !trusted || !ok { showSettings() }
        if !ok { say("Another program uses \(settings.shortcut.text). Choose a different shortcut.", error: true) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    // MARK: Shortcut

    func installHandler() {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { (NSApp.delegate as? AppDelegate)?.hotKeyPressed() }
            return noErr
        }, 1, &type, nil, nil)
    }

    @discardableResult
    func register(_ s: Shortcut) -> Bool {
        unregister()
        let id = EventHotKeyID(signature: 0x4C534854, id: 1) // "LSHT"
        return RegisterEventHotKey(UInt32(s.key), UInt32(s.modifiers), id, GetApplicationEventTarget(), 0, &hotKey) == noErr
    }

    func unregister() {
        if let h = hotKey { UnregisterEventHotKey(h) }
        hotKey = nil
    }

    func hotKeyPressed() {
        guard AXIsProcessTrusted() else {
            showSettings()
            return
        }
        guard let (a, b) = settings.pick() else {
            showSettings()
            return
        }
        Converter.run(a, b, switchKeyboard: settings.switchKeyboard)
    }

    // MARK: Settings window

    @objc func showSettings() {
        if window == nil { buildWindow() }
        loadWindow()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func buildWindow() {
        recordButton.bezelStyle = .rounded
        recordButton.target = self
        recordButton.action = #selector(record)
        let save = NSButton(title: "Save", target: self, action: #selector(saveSettings))
        let stack = NSStackView(views: [
            NSTextField(labelWithString: "Shortcut: click the button, then press 2 or more keys together"), recordButton,
            NSTextField(labelWithString: "Keyboard 1"), first,
            NSTextField(labelWithString: "Keyboard 2"), second,
            switchBox, status, save,
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        for view in [recordButton, first, second, status] as [NSView] {
            view.widthAnchor.constraint(equalToConstant: 400).isActive = true
        }
        status.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "Language Shortcuts"
        w.contentView = stack
        w.setContentSize(stack.fittingSize)
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.center()
        window = w
    }

    func loadWindow() {
        stopRecording()
        recorded = settings.shortcut
        recordButton.title = recorded.text
        keyboards = Keyboard.list()
        let pair = settings.pick()
        for (popup, chosen) in [(first, pair?.0), (second, pair?.1)] {
            popup.removeAllItems()
            for k in keyboards { popup.menu?.addItem(NSMenuItem(title: k.name, action: nil, keyEquivalent: "")) }
            if let i = keyboards.firstIndex(where: { $0.id == chosen?.id }) { popup.selectItem(at: i) }
        }
        switchBox.state = settings.switchKeyboard ? .on : .off
        if !AXIsProcessTrusted() {
            say("Permission is necessary: open System Settings > Privacy & Security > Accessibility, and turn on Language Shortcuts.", error: true)
        } else if pair == nil {
            say("Only one keyboard is available. Add a second one in System Settings > Keyboard > Input Sources.", error: true)
        } else {
            say("Select text in any app, then press the shortcut.", error: false)
        }
    }

    func say(_ text: String, error: Bool) {
        status.stringValue = text
        status.textColor = error ? .systemRed : .secondaryLabelColor
    }

    @objc func record() {
        guard monitor == nil else { return }
        unregister()
        recordButton.title = "Press the keys…"
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }
            var m = 0
            if event.modifierFlags.contains(.command) { m |= cmdKey }
            if event.modifierFlags.contains(.shift) { m |= shiftKey }
            if event.modifierFlags.contains(.option) { m |= optionKey }
            if event.modifierFlags.contains(.control) { m |= controlKey }
            let s = Shortcut(key: Int(event.keyCode), modifiers: m)
            if let problem = s.problem {
                self.say(problem, error: true)
            } else {
                self.recorded = s
                self.recordButton.title = s.text
                self.stopRecording()
                self.say("Click Save to use this shortcut.", error: false)
            }
            return nil
        }
    }

    func stopRecording() {
        guard let m = monitor else { return }
        NSEvent.removeMonitor(m)
        monitor = nil
        recordButton.title = recorded.text
        register(settings.shortcut)
    }

    func windowWillClose(_ notification: Notification) { stopRecording() }
    func windowDidResignKey(_ notification: Notification) { stopRecording() }

    @objc func saveSettings() {
        stopRecording()
        let i = first.indexOfSelectedItem, j = second.indexOfSelectedItem
        guard i >= 0, j >= 0, i != j else {
            say("Choose two different keyboards.", error: true)
            return
        }
        guard register(recorded) else {
            register(settings.shortcut)
            say("Another program uses \(recorded.text). Choose a different shortcut.", error: true)
            return
        }
        settings.shortcut = recorded
        settings.first = keyboards[i].id
        settings.second = keyboards[j].id
        settings.switchKeyboard = switchBox.state == .on
        say("Saved. Select text in any app, then press \(recorded.text).", error: false)
    }

    // MARK: Menu

    @objc func quit() { NSApp.terminate(nil) }

    @objc func uninstall() {
        let a = NSAlert()
        a.messageText = "Remove Language Shortcuts from this Mac?"
        a.addButton(withTitle: "Remove")
        a.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard a.runModal() == .alertFirstButtonReturn else { return }
        LoginItem.remove()
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        do { try FileManager.default.trashItem(at: Bundle.main.bundleURL, resultingItemURL: nil) } catch {
            alert("Move the app to the Trash yourself", error.localizedDescription)
        }
        NSApp.terminate(nil)
    }

    func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        NSApp.activate(ignoringOtherApps: true)
        a.runModal()
    }
}

// MARK: - Self-test

// Checks the conversion with the real U.S. and Thai layouts of macOS. Returns the number of failures.
func selfTest() -> Int32 {
    let all = Keyboard.list(all: true)
    guard let en = all.first(where: { $0.id == "com.apple.keylayout.US" }),
          let th = all.first(where: { $0.id == "com.apple.keylayout.Thai" }) else {
        print("layouts not found")
        return 99
    }
    let p = LayoutPair(en, th)
    var failed: Int32 = 0
    func check(_ name: String, _ ok: Bool) {
        print(ok ? "PASS" : "FAIL", name)
        if !ok { failed += 1 }
    }
    let sentence = "The quick brown fox JUMPS over 13 lazy dogs!"
    check("detect English", p.isFromA("l;ylfu") == true)
    check("detect Thai", p.isFromA("้ำสสน") == false)
    check("detect nothing", p.isFromA("  \n") == nil)
    check("English to Thai", p.convert("l;ylfu", fromA: true) == "สวัสดี")
    check("Thai to English", p.convert("้ำสสน", fromA: false) == "hello")
    check("keep other text", p.convert("สวัสดี\n ", fromA: false) == "l;ylfu\n ")
    check("round trip", p.convert(p.convert(sentence, fromA: true), fromA: false) == sentence)
    check("refuse one key", Shortcut(key: kVK_ANSI_A, modifiers: shiftKey).problem != nil)
    check("allow default", Shortcut.standard.problem == nil)
    check("find copy key", en.commandKey("c", fallback: 127) == CGKeyCode(kVK_ANSI_C))
    check("find copy key on Thai", th.commandKey("c", fallback: kVK_ANSI_C) == CGKeyCode(kVK_ANSI_C))
    return failed
}

if CommandLine.arguments.contains("--selftest") { exit(selfTest()) }

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
