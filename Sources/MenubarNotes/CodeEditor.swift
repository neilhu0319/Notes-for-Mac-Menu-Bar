import SwiftUI
import AppKit

// The "Code" tab: a fake IDE. Nothing runs; it just looks and types like an editor
// (syntax colors, line numbers, Tab = 4 spaces, auto-indent, Ln/Col status bar).

// MARK: Languages

enum CodeLang: String, CaseIterable, Identifiable {
    case python = "Python", javascript = "JavaScript", swift = "Swift", cpp = "C++", java = "Java"
    var id: String { rawValue }

    var fileName: String {
        switch self {
        case .python: "scratch.py"
        case .javascript: "scratch.js"
        case .swift: "scratch.swift"
        case .cpp: "scratch.cpp"
        case .java: "Scratch.java"
        }
    }

    var keywords: [String] {
        switch self {
        case .python: ["and", "as", "assert", "async", "await", "break", "class", "continue", "def", "del",
                       "elif", "else", "except", "False", "finally", "for", "from", "global", "if", "import",
                       "in", "is", "lambda", "None", "nonlocal", "not", "or", "pass", "raise", "return",
                       "self", "True", "try", "while", "with", "yield"]
        case .javascript: ["async", "await", "break", "case", "catch", "class", "const", "continue", "default",
                           "delete", "do", "else", "export", "extends", "false", "finally", "for", "function",
                           "if", "import", "in", "instanceof", "let", "new", "null", "of", "return", "static",
                           "super", "switch", "this", "throw", "true", "try", "typeof", "undefined", "var",
                           "void", "while", "yield"]
        case .swift: ["any", "as", "async", "await", "break", "case", "catch", "class", "continue", "default",
                      "defer", "do", "else", "enum", "extension", "false", "for", "func", "guard", "if",
                      "import", "in", "init", "inout", "is", "let", "nil", "private", "protocol", "public",
                      "repeat", "return", "self", "Self", "some", "static", "struct", "super", "switch",
                      "throw", "throws", "true", "try", "var", "where", "while"]
        case .cpp: ["auto", "bool", "break", "case", "catch", "char", "class", "const", "constexpr", "continue",
                    "default", "delete", "do", "double", "else", "enum", "false", "float", "for", "if",
                    "inline", "int", "long", "namespace", "new", "nullptr", "private", "protected", "public",
                    "return", "short", "signed", "sizeof", "static", "struct", "switch", "template", "this",
                    "throw", "true", "try", "typename", "unsigned", "using", "virtual", "void", "while"]
        case .java: ["abstract", "boolean", "break", "byte", "case", "catch", "char", "class", "continue",
                     "default", "do", "double", "else", "enum", "extends", "false", "final", "finally", "float",
                     "for", "if", "implements", "import", "instanceof", "int", "interface", "long", "new",
                     "null", "package", "private", "protected", "public", "return", "short", "static",
                     "super", "switch", "this", "throw", "throws", "true", "try", "var", "void", "while"]
        }
    }

    // One regex for comments (group 1) OR strings (group 2). Because it's a single left-to-right
    // scan, whichever starts first wins: a "#" inside a string stays a string, and vice versa.
    var commentOrString: String {
        switch self {
        case .python:
            #"(#.*$)|("""[\s\S]*?"""|'''[\s\S]*?'''|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*')"#
        default:
            #"(//.*$|/\*[\s\S]*?\*/)|("(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|`[^`]*`)"#
        }
    }
}

// MARK: Colors (VS Code "Dark+")

enum Theme {
    static func hex(_ v: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
    static let bg = hex(0x1E1E1E), chrome = hex(0x252526), accent = hex(0x007ACC)
    static let plain = hex(0xD4D4D4), keyword = hex(0x569CD6), string = hex(0xCE9178),
               comment = hex(0x6A9955), number = hex(0xB5CEA8), type = hex(0x4EC9B0),
               function = hex(0xDCDCAA), preproc = hex(0xC586C0)
    static let gutter = hex(0x858585), gutterActive = hex(0xC6C6C6)
    static let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
}

// MARK: Highlighter
// Repaints the whole text on each edit. Later passes overwrite earlier ones, so the order matters:
// numbers < Types < calls( < keywords < comments/strings.

enum Highlighter {
    static let base: [NSAttributedString.Key: Any] = [.font: Theme.font, .foregroundColor: Theme.plain]

    static func apply(_ storage: NSTextStorage, _ lang: CodeLang) {
        let text = storage.string
        let all = NSRange(location: 0, length: (text as NSString).length)

        func regex(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: .anchorsMatchLines) }
        func paint(_ p: String, _ color: NSColor, group: Int = 0) {
            for m in regex(p).matches(in: text, range: all) {
                storage.addAttribute(.foregroundColor, value: color, range: m.range(at: group))
            }
        }

        storage.beginEditing()
        storage.setAttributes(base, range: all)
        paint(#"\b\d+(\.\d+)?\b"#, Theme.number)
        paint(#"\b[A-Z][A-Za-z0-9_]*\b"#, Theme.type)
        paint(#"\b([A-Za-z_]\w*)\s*(?=\()"#, Theme.function, group: 1)
        paint(#"\b("# + lang.keywords.joined(separator: "|") + #")\b"#, Theme.keyword)
        if lang == .cpp { paint(#"^\s*#\s*\w+"#, Theme.preproc) }   // #include, #define
        for m in regex(lang.commentOrString).matches(in: text, range: all) {
            let isComment = m.range(at: 1).location != NSNotFound
            storage.addAttribute(.foregroundColor, value: isComment ? Theme.comment : Theme.string, range: m.range)
        }
        storage.endEditing()
    }
}

// MARK: Line numbers
// NSRulerView is AppKit's built-in "strip beside a scroll view" — it scrolls in sync for free.

final class LineNumberRuler: NSRulerView {
    private weak var textView: NSTextView?

    init(textView: NSTextView, scrollView: NSScrollView) {
        self.textView = textView
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clientView = textView
        ruleThickness = 34
        // Redraw the numbers whenever the text scrolls.
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification,
                                               object: scrollView.contentView, queue: .main) { [weak self] _ in
            self?.needsDisplay = true
        }
    }
    required init(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }   // y grows downward, same as the text view

    override func draw(_ dirtyRect: NSRect) {
        Theme.bg.setFill()
        bounds.fill()
        guard let tv = textView, let lm = tv.layoutManager, let tc = tv.textContainer else { return }

        let text = tv.string as NSString
        let caret = tv.selectedRange().location
        let caretLine = text.substring(to: min(caret, text.length)).filter { $0 == "\n" }.count + 1

        // Only lay out the lines that are actually on screen.
        let glyphs = lm.glyphRange(forBoundingRect: tv.visibleRect, in: tc)
        let chars = lm.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        var line = text.substring(to: chars.location).filter { $0 == "\n" }.count + 1

        func label(_ n: Int, _ frag: NSRect) {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: 10.5, weight: .regular),
                .foregroundColor: n == caretLine ? Theme.gutterActive : Theme.gutter]
            let s = "\(n)" as NSString
            let size = s.size(withAttributes: attrs)
            let y = convert(NSPoint(x: 0, y: frag.minY + tv.textContainerOrigin.y), from: tv).y
            s.draw(at: NSPoint(x: ruleThickness - size.width - 8, y: y + (frag.height - size.height) / 2),
                   withAttributes: attrs)
        }

        var i = chars.location
        while i < NSMaxRange(chars), i < text.length {
            label(line, lm.lineFragmentRect(forGlyphAt: lm.glyphIndexForCharacter(at: i), effectiveRange: nil))
            line += 1
            i = NSMaxRange(text.lineRange(for: NSRange(location: i, length: 0)))
        }
        // The empty last line (empty file, or text ending in "\n") lives in a separate "extra" fragment.
        if i >= text.length, !lm.extraLineFragmentRect.isEmpty { label(line, lm.extraLineFragmentRect) }
    }
}

// MARK: Editor view (AppKit NSTextView wrapped for SwiftUI)
// SwiftUI's TextEditor can't color individual words or catch the Tab key, so we drop down to NSTextView.

struct CodeEditor: NSViewRepresentable {
    struct Cursor { var line = 1, col = 1 }

    @Binding var text: String
    var lang: CodeLang
    @Binding var cursor: Cursor

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let sv = NSTextView.scrollableTextView()
        let tv = sv.documentView as! NSTextView
        _ = tv.layoutManager   // the ruler uses TextKit 1; touching this switches the view to it up front

        tv.delegate = context.coordinator
        tv.isRichText = false
        tv.allowsUndo = true
        // Mac "smart" typing breaks code ("curly quotes", -- to —, autocorrect).
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.isContinuousSpellCheckingEnabled = false
        tv.backgroundColor = Theme.bg
        tv.insertionPointColor = .white
        tv.typingAttributes = Highlighter.base
        // On current macOS the line-number ruler floats OVER the text instead of pushing it aside,
        // so start the text past the gutter (34pt) or the first characters of every line hide under it.
        tv.textContainerInset = NSSize(width: 4, height: 6)

        // No line wrapping, like a real IDE: long lines scroll sideways.
        tv.isHorizontallyResizable = true
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.textContainer?.widthTracksTextView = false
        tv.textContainer?.containerSize = tv.maxSize
        sv.hasHorizontalScroller = true
        sv.autohidesScrollers = true
        sv.backgroundColor = Theme.bg

        sv.verticalRulerView = LineNumberRuler(textView: tv, scrollView: sv)
        sv.hasVerticalRuler = true
        sv.rulersVisible = true

        tv.string = text
        Highlighter.apply(tv.textStorage!, lang)
        context.coordinator.lang = lang
        // If the saved code has a line wider than the panel, the first layout starts scrolled 34pt right,
        // hiding the start of every line under the gutter. Once laid out, snap to the top-left.
        DispatchQueue.main.async { tv.scrollRangeToVisible(NSRange(location: 0, length: 0)) }
        return sv
    }

    func updateNSView(_ sv: NSScrollView, context: Context) {
        context.coordinator.parent = self
        let tv = sv.documentView as! NSTextView
        // Only touch the view when something changed from outside (language switch, or text loaded);
        // resetting it on every keystroke would jump the cursor to the end.
        guard tv.string != text || context.coordinator.lang != lang else { return }
        if tv.string != text { tv.string = text }
        context.coordinator.lang = lang
        Highlighter.apply(tv.textStorage!, lang)
        sv.verticalRulerView?.needsDisplay = true
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CodeEditor
        var lang: CodeLang?
        init(_ parent: CodeEditor) { self.parent = parent }

        func textDidChange(_ note: Notification) {
            guard let tv = note.object as? NSTextView, let lang else { return }
            Highlighter.apply(tv.textStorage!, lang)
            parent.text = tv.string   // -> store -> auto-saved to notes.json
            tv.enclosingScrollView?.verticalRulerView?.needsDisplay = true
        }

        func textViewDidChangeSelection(_ note: Notification) {
            guard let tv = note.object as? NSTextView else { return }
            let ns = tv.string as NSString
            let loc = tv.selectedRange().location
            let lineStart = ns.lineRange(for: NSRange(location: loc, length: 0)).location
            let pos = Cursor(line: ns.substring(to: loc).filter { $0 == "\n" }.count + 1, col: loc - lineStart + 1)
            tv.enclosingScrollView?.verticalRulerView?.needsDisplay = true   // move the bright line number
            // Async: this can fire while SwiftUI is mid-update, and state can't change during an update.
            DispatchQueue.main.async { self.parent.cursor = pos }
        }

        // Typing } ) or ] on a line that's only indentation pulls it back one level, so it lines up
        // with the line that opened the block.
        func textView(_ tv: NSTextView, shouldChangeTextIn r: NSRange, replacementString s: String?) -> Bool {
            guard let s, ["}", ")", "]"].contains(s), r.length == 0 else { return true }
            let ns = tv.string as NSString
            let lineStart = ns.lineRange(for: NSRange(location: r.location, length: 0)).location
            let before = ns.substring(with: NSRange(location: lineStart, length: r.location - lineStart))
            guard before.count >= 4, before.allSatisfy({ $0 == " " }) else { return true }
            tv.insertText(String(before.dropLast(4)) + s, replacementRange: NSRange(location: lineStart, length: before.count))
            return false
        }

        // Intercept editor keys: Tab, Shift-Tab, Return.
        func textView(_ tv: NSTextView, doCommandBy sel: Selector) -> Bool {
            let ns = tv.string as NSString
            let range = tv.selectedRange()
            let line = ns.lineRange(for: NSRange(location: range.location, length: 0))

            switch sel {
            case #selector(NSResponder.insertTab(_:)):
                tv.insertText("    ", replacementRange: range)
                return true

            case #selector(NSResponder.insertBacktab(_:)):   // Shift-Tab: remove up to 4 leading spaces
                let spaces = min(4, ns.substring(with: line).prefix { $0 == " " }.count)
                let cut = NSRange(location: line.location, length: spaces)
                if spaces > 0, tv.shouldChangeText(in: cut, replacementString: "") {
                    tv.replaceCharacters(in: cut, with: "")
                    tv.didChangeText()
                }
                return true

            case #selector(NSResponder.deleteBackward(_:)):
                // Inside the indentation, Backspace undoes a whole Tab: back to the previous 4-space stop.
                // Anywhere else (or with text selected) it's a normal 1-character delete.
                let before = ns.substring(with: NSRange(location: line.location, length: range.location - line.location))
                guard range.length == 0, !before.isEmpty, before.allSatisfy({ $0 == " " }) else { return false }
                let n = before.count % 4 == 0 ? 4 : before.count % 4
                let cut = NSRange(location: range.location - n, length: n)
                if tv.shouldChangeText(in: cut, replacementString: "") {
                    tv.replaceCharacters(in: cut, with: "")
                    tv.didChangeText()
                }
                return true

            case #selector(NSResponder.insertNewline(_:)):   // keep the indent; add one after ":" "{" "(" "["
                let before = ns.substring(with: NSRange(location: line.location, length: range.location - line.location))
                let base = String(before.prefix { $0 == " " || $0 == "\t" })
                let last = before.trimmingCharacters(in: .whitespaces).last.map(String.init) ?? ""
                let inner = ":{([".contains(last) && !last.isEmpty ? base + "    " : base
                let next = NSMaxRange(range) < ns.length ? ns.substring(with: NSRange(location: NSMaxRange(range), length: 1)) : ""
                if ["{": "}", "(": ")", "[": "]"][last] == next {
                    // Cursor between a pair like {|}: open it into three lines, cursor on the indented middle one,
                    // closer back at the outer level.
                    tv.insertText("\n" + inner + "\n" + base, replacementRange: range)
                    tv.setSelectedRange(NSRange(location: range.location + 1 + inner.count, length: 0))
                } else {
                    tv.insertText("\n" + inner, replacementRange: range)
                }
                return true

            default:
                return false
            }
        }
    }
}

// MARK: The tab's chrome: file tab + language picker on top, blue status bar at the bottom

struct CodePane: View {
    @EnvironmentObject var store: NotesStore
    @State private var cursor = CodeEditor.Cursor()

    private var lang: CodeLang { CodeLang(rawValue: store.data.codeLang ?? "") ?? .python }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 9)).foregroundStyle(Color(nsColor: Theme.keyword))
                    Text(lang.fileName).font(.system(size: 11, design: .monospaced))
                }
                .padding(.horizontal, 10)
                .frame(maxHeight: .infinity)
                .background(Color(nsColor: Theme.bg))
                .overlay(alignment: .top) { Rectangle().fill(Color(nsColor: Theme.accent)).frame(height: 1) }
                Spacer()
                Menu(lang.rawValue) {
                    ForEach(CodeLang.allCases) { l in Button(l.rawValue) { store.setCodeLang(l.rawValue) } }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(store.data.code ?? "", forType: .string)
                } label: { Image(systemName: "doc.on.doc") }
                .buttonStyle(.borderless)
                .help("Copy all code")
                .padding(.horizontal, 8)
            }
            .font(.system(size: 11))
            .frame(height: 28)
            .background(Color(nsColor: Theme.chrome))

            CodeEditor(text: Binding(get: { store.data.code ?? "" }, set: { store.setCode($0) }),
                       lang: lang, cursor: $cursor)

            HStack(spacing: 12) {
                Text("Ln \(cursor.line), Col \(cursor.col)")
                Text("Spaces: 4")
                Text("UTF-8")
                Spacer()
                Text(lang.rawValue)
            }
            .font(.system(size: 10))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .frame(height: 20)
            .background(Color(nsColor: Theme.accent))
        }
        .foregroundStyle(Color(nsColor: Theme.plain))
        .environment(\.colorScheme, .dark)   // the IDE is always dark, even in light mode
    }
}
