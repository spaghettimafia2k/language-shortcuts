// Language Shortcuts for macOS.
// Select text, press the shortcut, and the text is re-typed as if the other keyboard had been active.
import AppKit
import Carbon.HIToolbox

// MARK: - Keyboards

// Marks the output of a dead key, for example the acute accent on a Spanish keyboard.
let dead: Unicode.Scalar = "\u{E000}"

struct Keyboard {
    let source: TISInputSource?
    let id: String
    var name: String
    let layout: Data
    var japanese = false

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

    // Japanese text is typed as romaji, on the same letter keys as an English keyboard.
    private init(japaneseOn us: Keyboard) {
        let filter = [kTISPropertyInputModeID as String: "com.apple.inputmethod.Japanese"] as CFDictionary
        let sources = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource]
        source = sources?.first
        id = "japanese-romaji"
        name = "Japanese (romaji)"
        layout = us.layout
        japanese = true
    }

    // all: also the layouts that are part of macOS but that the user did not add
    static func list(all: Bool = false) -> [Keyboard] {
        let filter = [kTISPropertyInputSourceType as String: kTISTypeKeyboardLayout as String] as CFDictionary
        guard let sources = TISCreateInputSourceList(filter, all)?.takeRetainedValue() as? [TISInputSource] else { return [] }
        return sources.compactMap { Keyboard($0) }
    }

    static let builtIn = ["US", "Thai", "Spanish-ISO", "LatinAmerican", "French", "German", "Italian-Pro", "Brazilian-ABNT2",
                          "Portuguese", "Russian", "Ukrainian-PC", "Greek", "Arabic", "Hebrew"].map { "com.apple.keylayout." + $0 }

    // The keyboards that the user added first, then Japanese and the built-in languages.
    static func choices() -> [Keyboard] {
        let added = list()
        let every = list(all: true)
        var result = added
        if let us = every.first(where: { $0.id == builtIn[0] }) { result.append(Keyboard(japaneseOn: us)) }
        for id in builtIn where !added.contains(where: { $0.id == id }) {
            guard let k = every.first(where: { $0.id == id }) else { continue }
            result.append(Keyboard(notAdded: k))
        }
        return result
    }

    private init(notAdded k: Keyboard) {
        source = nil
        id = k.id
        name = k.name
        layout = k.layout
    }

    var title: String { source == nil ? name + " (not added)" : name }

    static var current: Keyboard? {
        TISCopyCurrentKeyboardLayoutInputSource().flatMap { Keyboard($0.takeRetainedValue()) }
    }

    // modifiers: Carbon flags such as shiftKey
    func character(_ key: Int, _ modifiers: Int) -> String? {
        var state: UInt32 = 0
        if let s = translate(key, modifiers, OptionBits(0), &state) { return s }
        guard state != 0 else { return nil }
        // A dead key types nothing by itself. Ask again for the accent that it shows.
        state = 0
        return translate(key, modifiers, OptionBits(kUCKeyTranslateNoDeadKeysMask), &state).map { String(dead) + $0 }
    }

    private func translate(_ key: Int, _ modifiers: Int, _ options: OptionBits, _ state: inout UInt32) -> String? {
        layout.withUnsafeBytes { raw -> String? in
            guard let table = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            var length = 0
            var chars = [UniChar](repeating: 0, count: 8)
            let status = UCKeyTranslate(table, UInt16(key), UInt16(kUCKeyActionDown), UInt32((modifiers >> 8) & 0xFF),
                                        UInt32(LMGetKbdType()), options, &state, chars.count, &length, &chars)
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

// Accents: a dead key and the next letter make one character.
enum Accent {
    private static let marks: [Unicode.Scalar: Unicode.Scalar] = [
        "\u{B4}": "\u{301}", "'": "\u{301}", "\u{384}": "\u{301}", "`": "\u{300}", "^": "\u{302}", "\u{2C6}": "\u{302}",
        "\u{A8}": "\u{308}", "\"": "\u{308}", "~": "\u{303}", "\u{2DC}": "\u{303}", "\u{B8}": "\u{327}", "\u{2DA}": "\u{30A}",
        "\u{B0}": "\u{30A}", "\u{2D8}": "\u{306}", "\u{2C7}": "\u{30C}", "\u{2D9}": "\u{307}", "\u{2DB}": "\u{328}", "\u{2DD}": "\u{30B}",
    ]

    static func mark(_ spacing: Unicode.Scalar) -> Unicode.Scalar? { marks[spacing] }

    private static func join(_ letter: Unicode.Scalar, _ mark: Unicode.Scalar?) -> Unicode.Scalar? {
        guard let mark = mark, letter.properties.isAlphabetic else { return nil }
        let s = (String(letter) + String(mark)).precomposedStringWithCanonicalMapping.unicodeScalars
        return s.count == 1 ? s.first : nil
    }

    // Splits one character into its letter and its accent. Nil if it has no single accent.
    static func split(_ c: Unicode.Scalar) -> (letter: String, mark: String)? {
        guard c.value >= 0xC0 else { return nil }
        let s = Array(String(c).decomposedStringWithCanonicalMapping.unicodeScalars)
        guard s.count == 2, (0x300...0x36F).contains(s[1].value) else { return nil }
        return (String(s[0]), String(s[1]))
    }

    // Text can hold an accent as a separate character after its letter. Make it one character.
    static func joinMarks(_ text: String) -> [Unicode.Scalar] {
        var r: [Unicode.Scalar] = []
        for c in text.unicodeScalars {
            if (0x300...0x36F).contains(c.value), let last = r.last, let joined = join(last, c) {
                r[r.count - 1] = joined
            } else {
                r.append(c)
            }
        }
        return r
    }

    static func applyDeadKeys(_ text: String) -> String {
        let s = Array(text.unicodeScalars)
        var r = String.UnicodeScalarView()
        var i = 0
        while i < s.count {
            guard s[i] == dead, i + 1 < s.count else {
                r.append(s[i])
                i += 1
                continue
            }
            let accent = s[i + 1]
            i += 2
            if i < s.count, let joined = join(s[i], mark(accent)) {
                r.append(joined)
                i += 1
            } else {
                r.append(accent)
                if i < s.count, s[i] == " " { i += 1 } // accent + Space types the accent only
            }
        }
        return String(r)
    }
}

// Japanese: romaji to hiragana and back. Kanji stays as it is.
enum Kana {
    // kana, then its spellings. The first spelling is used from kana to romaji.
    private static let table: String =
        "あ a|い i|う u|え e|お o|か ka|き ki|く ku|け ke|こ ko|が ga|ぎ gi|ぐ gu|げ ge|ご go|さ sa|し shi si ci|す su|" +
        "せ se|そ so|ざ za|じ ji zi|ず zu|ぜ ze|ぞ zo|た ta|ち chi ti|つ tsu tu|て te|と to|だ da|ぢ di|づ du|で de|ど do|" +
        "な na|に ni|ぬ nu|ね ne|の no|は ha|ひ hi|ふ fu hu|へ he|ほ ho|ば ba|び bi|ぶ bu|べ be|ぼ bo|ぱ pa|ぴ pi|ぷ pu|" +
        "ぺ pe|ぽ po|ま ma|み mi|む mu|め me|も mo|ら ra|り ri|る ru|れ re|ろ ro|や ya|ゆ yu|よ yo|わ wa|を wo|うぃ wi|" +
        "うぇ we|ゔ vu|きゃ kya|きぃ kyi|きゅ kyu|きぇ kye|きょ kyo|ぎゃ gya|ぎぃ gyi|ぎゅ gyu|ぎぇ gye|ぎょ gyo|にゃ nya|にぃ nyi|" +
        "にゅ nyu|にぇ nye|にょ nyo|ひゃ hya|ひぃ hyi|ひゅ hyu|ひぇ hye|ひょ hyo|びゃ bya|びぃ byi|びゅ byu|びぇ bye|びょ byo|" +
        "ぴゃ pya|ぴぃ pyi|ぴゅ pyu|ぴぇ pye|ぴょ pyo|みゃ mya|みぃ myi|みゅ myu|みぇ mye|みょ myo|りゃ rya|りぃ ryi|りゅ ryu|" +
        "りぇ rye|りょ ryo|しゃ sha sya|ちゃ cha tya cya|じゃ ja zya jya|ぢゃ dya|しゅ shu syu|ちゅ chu tyu cyu|" +
        "じゅ ju zyu jyu|ぢゅ dyu|しょ sho syo|ちょ cho tyo cyo|じょ jo zyo jyo|ぢょ dyo|しぇ she sye|ちぇ che tye|" +
        "じぇ je zye|てぃ thi|でぃ dhi|とぅ twu|どぅ dwu|ふぁ fa|ゔぁ va|ふぃ fi|ゔぃ vi|ふぇ fe|ゔぇ ve|ふぉ fo|ゔぉ vo|くぁ qa|" +
        "くぃ qi|くぇ qe|くぉ qo|ぁ la xa|ぃ li xi|ぅ lu xu|ぇ le xe|ぉ lo xo|ゃ lya xya|ゅ lyu xyu|ょ lyo xyo|" +
        "ゎ lwa xwa|っ ltu xtu ltsu xtsu|。 .|、 ,|ー -|「 [|」 ]|・ /|？ ?|！ !|〜 ~"

    private static let maps: (toKana: [String: String], toRomaji: [String: String]) = {
        var k: [String: String] = [:], r: [String: String] = [:]
        for row in table.split(separator: "|") {
            let w = row.split(separator: " ").map(String.init)
            r[w[0]] = w[1]
            for spelling in w.dropFirst() { k[spelling] = w[0] }
        }
        return (k, r)
    }()

    static func isJapanese(_ c: Unicode.Scalar) -> Bool {
        (0x3001...0x30FF).contains(c.value) || (0x4E00...0x9FFF).contains(c.value) || (0xFF01...0xFF5E).contains(c.value)
    }

    private static func string(_ s: ArraySlice<Unicode.Scalar>) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: s)
        return String(view)
    }

    private static let vowelsAndY = Set("aiueoy".unicodeScalars)
    private static let vowels = Set("aiueo".unicodeScalars)
    private static func isLetter(_ c: Unicode.Scalar) -> Bool { ("a"..."z").contains(c) }

    static func toKana(_ text: String) -> String {
        let original = Array(text.unicodeScalars)
        // Only A-Z, so that the number of characters stays the same.
        let low = original.map { ("A"..."Z").contains($0) ? Unicode.Scalar($0.value + 32)! : $0 }
        var r = ""
        var i = 0
        outer: while i < low.count {
            for n in stride(from: min(4, low.count - i), to: 0, by: -1) {
                if let hit = maps.toKana[string(low[i..<i + n])] {
                    r += hit
                    i += n
                    continue outer
                }
            }
            let c = low[i]
            let next = i + 1 < low.count ? low[i + 1] : nil
            let third = i + 2 < low.count ? low[i + 2] : nil
            if c == "n" {
                r += "ん"
                // "nn" is one ん, but "nni" is ん + に, as in "konnichiha".
                let double = next == "n" && !(third.map { vowelsAndY.contains($0) } ?? false)
                i += next == "'" || double ? 2 : 1
            } else if isLetter(c) && (c == next || (c == "t" && next == "c")) {
                r += "っ"
                i += 1
            } else {
                r.unicodeScalars.append(original[i])
                i += 1
            }
        }
        return r
    }

    static func toRomaji(_ text: [Unicode.Scalar]) -> [Unicode.Scalar] {
        let kana = text.map { (0x30A1...0x30F6).contains($0.value) ? Unicode.Scalar($0.value - 0x60)! : $0 } // katakana
        var r: [Unicode.Scalar] = []
        var i = 0
        while i < kana.count {
            var (part, length) = romaji(kana, i)
            let next = i + length < kana.count ? romaji(kana, i + length).0.unicodeScalars.first : nil
            if kana[i] == "ん" {
                part = next.map { vowelsAndY.contains($0) } ?? false ? "n'" : "n"
            } else if kana[i] == "っ", length == 1, let n = next, isLetter(n), n != "n", !vowels.contains(n) {
                part = String(n)
            }
            r += Array(part.unicodeScalars)
            i += length
        }
        return r
    }

    private static func romaji(_ kana: [Unicode.Scalar], _ i: Int) -> (String, Int) {
        for n in stride(from: min(2, kana.count - i), to: 0, by: -1) {
            if let hit = maps.toRomaji[string(kana[i..<i + n])] { return (hit, n) }
        }
        let c = kana[i]
        if c == "ん" { return ("n", 1) }
        if (0xFF01...0xFF5E).contains(c.value) { return (String(Unicode.Scalar(c.value - 0xFEE0)!), 1) } // full-width letters
        return (c.value == 0x3000 ? " " : String(c), 1)
    }
}

struct LayoutPair {
    private let a: Keyboard, b: Keyboard
    private var aToB: [String: String] = [:]
    private var bToA: [String: String] = [:]
    private var inA = Set<String>()
    private var inB = Set<String>()
    // Characters that need the Option key. People type an accent key and a letter instead, if that is possible.
    private var optionA = Set<String>()
    private var optionB = Set<String>()

    init(_ a: Keyboard, _ b: Keyboard) {
        self.a = a
        self.b = b
        // Order matters: when one character is on two keys, the plain key wins.
        for modifiers in [0, shiftKey, optionKey, optionKey | shiftKey] {
            let plainA = inA, plainB = inB
            for key in typingKeys {
                let ca = a.character(key, modifiers), cb = b.character(key, modifiers)
                LayoutPair.add(ca, cb, &aToB, &inA)
                LayoutPair.add(cb, ca, &bToA, &inB)
            }
            if modifiers & optionKey != 0 {
                optionA.formUnion(inA.subtracting(plainA))
                optionB.formUnion(inB.subtracting(plainB))
            }
        }
    }

    private static func add(_ from: String?, _ to: String?, _ map: inout [String: String], _ set: inout Set<String>) {
        guard let from = from, let head = from.unicodeScalars.first else { return }
        var names = [from]
        if head == dead, let accent = from.unicodeScalars.dropFirst().first {
            names = [String(accent)]
            if let mark = Accent.mark(accent) { names.append(String(mark)) }
        }
        for s in names {
            set.insert(s)
            if let to = to, map[s] == nil { map[s] = to }
        }
    }

    private func canType(_ k: Keyboard, _ set: Set<String>, _ c: Unicode.Scalar) -> Bool {
        if k.japanese { return Kana.isJapanese(c) }
        if set.contains(String(c)) { return true }
        guard let parts = Accent.split(c) else { return false }
        return set.contains(parts.letter) && set.contains(parts.mark)
    }

    // Uses the characters that only one of the two layouts can type. Nil means the text does not tell.
    func isFromA(_ text: String) -> Bool? {
        var na = 0, nb = 0
        for c in Accent.joinMarks(text) {
            let isA = canType(a, inA, c), isB = canType(b, inB, c)
            if isA && !isB { na += 1 }
            if isB && !isA { nb += 1 }
        }
        return na == nb ? nil : na > nb
    }

    func convert(_ text: String, fromA: Bool) -> String {
        let map = fromA ? aToB : bToA, option = fromA ? optionA : optionB
        // Scalars, not Characters: a Thai vowel or tone mark is its own key press.
        var input = Accent.joinMarks(text)
        if (fromA ? a : b).japanese { input = Kana.toRomaji(input) }
        var result = ""
        var i = 0
        outer: while i < input.count {
            if option.contains(String(input[i])), let parts = Accent.split(input[i]),
               !option.contains(parts.mark), let accent = map[parts.mark] {
                result += accent + (map[parts.letter] ?? parts.letter)
                i += 1
                continue
            }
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
            if let parts = Accent.split(input[i]), let accent = map[parts.mark] {
                result += accent + (map[parts.letter] ?? parts.letter)
            } else {
                result.unicodeScalars.append(input[i])
            }
            i += 1
        }
        result = Accent.applyDeadKeys(result)
        return (fromA ? b : a).japanese ? Kana.toKana(result) : result
    }
}

// MARK: - Settings

struct Shortcut {
    var key: Int
    var modifiers: Int // Carbon flags

    static let standard = Shortcut(key: kVK_Space, modifiers: cmdKey | shiftKey)

    var problem: String? {
        // A damaged saved value must not stop the app at start.
        guard (0...127).contains(key), (0...0xFFFF).contains(modifiers) else { return "This shortcut is not valid." }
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

    // Finds the two chosen keyboards. Falls back to the first two different ones that the user added.
    func pick() -> (Keyboard, Keyboard)? {
        let all = Keyboard.choices(), added = Keyboard.list()
        let savedSecond = all.first { $0.id == second }
        guard let a = all.first(where: { $0.id == first }) ?? added.first(where: { $0.id != savedSecond?.id }),
              let b = (savedSecond?.id == a.id ? nil : savedSecond) ?? added.first(where: { $0.id != a.id }) else { return nil }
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
        var ours = board.changeCount
        // Some apps write the clipboard in more than one step. Wait until the count stops changing.
        repeat {
            ours = board.changeCount
            usleep(30_000)
        } while board.changeCount != ours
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
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app?.processIdentifier else { return }
            press(active.commandKey("v", fallback: kVK_ANSI_V))
            usleep(1_000_000) // give slow apps time to read the clipboard
        }
        if switchKeyboard, let target = (fromA ? b : a).source { TISSelectInputSource(target) }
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
            NSTextField(labelWithString: "Language 1"), first,
            NSTextField(labelWithString: "Language 2"), second,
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
        keyboards = Keyboard.choices()
        let pair = settings.pick()
        for (popup, chosen) in [(first, pair?.0), (second, pair?.1)] {
            popup.removeAllItems()
            for k in keyboards { popup.menu?.addItem(NSMenuItem(title: k.title, action: nil, keyEquivalent: "")) }
            if let i = keyboards.firstIndex(where: { $0.id == chosen?.id }) { popup.selectItem(at: i) }
        }
        switchBox.state = settings.switchKeyboard ? .on : .off
        if !AXIsProcessTrusted() {
            say("Permission is necessary: open System Settings > Privacy & Security > Accessibility, and turn on Language Shortcuts.", error: true)
        } else if pair == nil {
            say("Choose the second language, then click Save.", error: true)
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
            say("Choose two different languages.", error: true)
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

// Checks the conversion with the real layouts of macOS. Returns the number of failures.
func selfTest() -> Int32 {
    let all = Keyboard.choices()
    func find(_ id: String) -> Keyboard? { all.first { $0.id == id || $0.id == "com.apple.keylayout." + id } }
    print("languages:", all.map { $0.title }.joined(separator: ", "))
    for id in Keyboard.builtIn where find(id) == nil { print("missing layout:", id) }
    guard let en = find("US"), let th = find("Thai"), let es = find("Spanish-ISO"), let fr = find("French"),
          let ru = find("Russian"), let ja = find("japanese-romaji") else {
        print("layouts not found")
        return 99
    }
    let p = LayoutPair(en, th), j = LayoutPair(en, ja), e = LayoutPair(en, es)
    var failed: Int32 = 0
    func check(_ name: String, _ ok: Bool) {
        print(ok ? "PASS" : "FAIL", name)
        if !ok { failed += 1 }
    }
    // Each row is checked in both directions.
    let rows: [(Keyboard, Keyboard, String, String)] = [
        (en, th, "l;ylfu", "สวัสดี"),
        (en, th, "hello", "้ำสสน"),
        (en, es, "canci'on", "canción"),
        (en, es, "ma;ana", "mañana"),
        (en, fr, "[etes", "êtes"),
        (en, fr, "2t2", "été"),
        (en, fr, "qwerty", "azerty"),
        (en, fr, "bonjourm 9q vq", "bonjour, ça va"),
        (en, ja, "konnichiha", "こんにちは"),
        (en, ja, "hello", "へっぉ"),
        (en, ja, "toukyou", "とうきょう"),
        (en, ja, "gakkou.", "がっこう。"),
        (en, ja, "ra-men", "らーめん"),
        (en, ja, "kon'ya", "こんや"),
        (en, ja, "zasshi", "ざっし"),
        (fr, ja, "sqkurq", "さくら"),
        (en, ru, "ghbdtn", "привет"),
    ]
    for (a, b, x, y) in rows {
        let q = LayoutPair(a, b)
        let there = q.convert(x, fromA: true), back = q.convert(y, fromA: false)
        check("\(x) > \(y), got \(there)", there == y)
        check("\(y) > \(x), got \(back)", back == x)
    }
    check("detect Spanish", e.isFromA("mañana ¿") != true)
    check("separate accent", e.convert("cancio\u{301}n", fromA: false) == "canci'on")
    check("detect Japanese", j.isFromA("こんにちは") == false)
    check("detect romaji", j.isFromA("konnichiha") == true)
    check("three n", j.convert("konnnichiha", fromA: true) == "こんにちは")
    check("katakana", j.convert("カメラ", fromA: false) == "kamera")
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
