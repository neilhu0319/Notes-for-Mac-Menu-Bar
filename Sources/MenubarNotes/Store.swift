import Foundation

// Plain data. Codable = Swift can turn these into JSON and back for free.
struct NoteTab: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
}

struct Note: Codable, Identifiable, Hashable {
    var id = UUID()
    var tabID: UUID?          // nil = not in any tab (still shows under "Notes")
    // Optional on purpose: notes saved before titles existed have no "name" key in the JSON.
    // Codable treats a missing key as nil for Optionals, but as a load error for plain Strings.
    var name: String?
    var isPrivate: Bool?      // Optional for the same reason as `name`: older notes don't have it.
    var text: String = ""
    var updated = Date()

    var locked: Bool { isPrivate ?? false }

    // Shown in the list: your title if you set one, otherwise the note's first line.
    // Private notes never show their text in the list.
    var title: String {
        if let name, !name.trimmingCharacters(in: .whitespaces).isEmpty { return name }
        if locked { return "Private note" }
        let first = text.split(separator: "\n", omittingEmptySubsequences: true).first
        return first.map(String.init) ?? "Empty note"
    }
}

struct NotesData: Codable {
    var tabs: [NoteTab] = []   // start with no tabs: notes live under "Notes" until you make some
    var notes: [Note] = []
    var scratch: String?      // the Scratch tab's text; Optional so older notes.json files still load
    var code: String?         // the Code tab's text (Optional for the same reason)
    var codeLang: String?     // the Code tab's language, e.g. "Python"
}

// The single source of truth. @Published makes SwiftUI redraw whenever `data` changes,
// and didSet writes it to disk on every change, so there's no "Save" button to forget.
final class NotesStore: ObservableObject {
    @Published var data: NotesData { didSet { save() } }

    private let fileURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MenubarNotes", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("notes.json")
    }()

    init() {
        if let raw = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(NotesData.self, from: raw) {
            data = decoded
        } else {
            data = NotesData()
        }
    }

    private func save() {
        guard let raw = try? JSONEncoder().encode(data) else { return }
        // .atomic writes to a temp file then swaps it in, so a crash mid-write can't corrupt notes.json
        try? raw.write(to: fileURL, options: .atomic)
    }

    // MARK: Notes

    func notes(in tabID: UUID?) -> [Note] {
        data.notes
            .filter { tabID == nil || $0.tabID == tabID }
            .sorted { $0.updated > $1.updated }
    }

    func addNote(tabID: UUID?) -> Note {
        let note = Note(tabID: tabID)
        data.notes.append(note)
        return note
    }

    func updateText(_ id: UUID, _ text: String) {
        guard let i = data.notes.firstIndex(where: { $0.id == id }) else { return }
        data.notes[i].text = text
        data.notes[i].updated = Date()
    }

    func updateName(_ id: UUID, _ name: String) {
        guard let i = data.notes.firstIndex(where: { $0.id == id }) else { return }
        data.notes[i].name = name
        data.notes[i].updated = Date()
    }

    func setScratch(_ text: String) {
        data.scratch = text
    }

    func setCode(_ text: String) { data.code = text }
    func setCodeLang(_ lang: String) { data.codeLang = lang }

    func setPrivate(_ id: UUID, _ on: Bool) {
        guard let i = data.notes.firstIndex(where: { $0.id == id }) else { return }
        data.notes[i].isPrivate = on
    }

    func moveNote(_ id: UUID, to tabID: UUID?) {
        guard let i = data.notes.firstIndex(where: { $0.id == id }) else { return }
        data.notes[i].tabID = tabID
    }

    func deleteNote(_ id: UUID) {
        data.notes.removeAll { $0.id == id }
    }

    // MARK: Tabs

    func addTab(_ name: String) -> NoteTab {
        let tab = NoteTab(name: name)
        data.tabs.append(tab)
        return tab
    }

    func renameTab(_ id: UUID, _ name: String) {
        guard let i = data.tabs.firstIndex(where: { $0.id == id }) else { return }
        data.tabs[i].name = name
    }

    // Deleting a tab keeps its notes (they fall back to "Notes") so you never lose writing by accident.
    func deleteTab(_ id: UUID) {
        var d = data   // mutate a copy, assign once -> one save instead of many
        d.tabs.removeAll { $0.id == id }
        for i in d.notes.indices where d.notes[i].tabID == id { d.notes[i].tabID = nil }
        data = d
    }
}
