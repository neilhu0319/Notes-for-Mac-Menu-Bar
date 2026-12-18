import SwiftUI
import LocalAuthentication

struct ContentView: View {
    @EnvironmentObject var store: NotesStore

    @State private var selectedTab: UUID? = nil      // nil = "Notes" (every note)
    @State private var showScratch = true            // true = the Scratch tab is showing (the default)
    @State private var showCode = false              // true = the Code tab is showing
    @State private var openNoteID: UUID? = nil       // nil = showing the list
    @State private var tabEdit: TabEdit? = nil       // non-nil = name field is showing
    @State private var tabDraft = ""

    @State private var pendingDelete: PendingDelete? = nil   // non-nil = "Are you sure?" bar is showing

    enum TabEdit: Equatable { case adding, renaming(UUID) }
    enum PendingDelete: Equatable { case note(UUID), tab(UUID) }

    var body: some View {
        VStack(spacing: 0) {
            tabBar
            if tabEdit != nil { tabNameField }
            Divider()
            if showCode {
                CodePane()
            } else if showScratch {
                scratchPad
            } else if let id = openNoteID, let note = store.data.notes.first(where: { $0.id == id }) {
                editor(note)
            } else {
                noteList
            }
            Divider()
            if pendingDelete != nil { confirmBar } else { footer }
        }
        .frame(width: 360, height: 440)
        // Every time the panel opens, start on Scratch.
        .onReceive(NotificationCenter.default.publisher(for: .notebarWillOpen)) { _ in
            showScratch = true; showCode = false
        }
    }

    // MARK: Tabs row

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                Button { showScratch = true; showCode = false } label: { Label("Scratch", systemImage: "pencil") }
                    .buttonStyle(.borderless)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(showScratch && !showCode ? Color.accentColor.opacity(0.25) : .clear,
                                in: RoundedRectangle(cornerRadius: 6))
                Button { showCode = true; showScratch = false } label: {
                    Label("Code", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                    .buttonStyle(.borderless)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(showCode ? Color.accentColor.opacity(0.25) : .clear,
                                in: RoundedRectangle(cornerRadius: 6))
                tabButton("Notes", id: nil)
                ForEach(store.data.tabs) { tab in
                    tabButton(tab.name, id: tab.id)
                        .contextMenu {   // right-click a tab
                            Button("Rename") { tabDraft = tab.name; tabEdit = .renaming(tab.id) }
                            Button("Delete (keeps its notes)", role: .destructive) {
                                pendingDelete = .tab(tab.id)
                            }
                        }
                }
                Button { tabDraft = ""; tabEdit = .adding } label: { Image(systemName: "plus") }
                    .buttonStyle(.borderless)
                    .help("New tab")
            }
            .padding(8)
        }
    }

    private func tabButton(_ name: String, id: UUID?) -> some View {
        Button(name) { selectedTab = id; openNoteID = nil; showScratch = false; showCode = false }
            .buttonStyle(.borderless)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(selectedTab == id && !showScratch && !showCode ? Color.accentColor.opacity(0.25) : .clear,
                        in: RoundedRectangle(cornerRadius: 6))
    }

    // Inline field for naming a new tab or renaming one (simpler and more reliable
    // inside a menu bar panel than a pop-up alert).
    private var tabNameField: some View {
        HStack {
            TextField(tabEdit == .adding ? "New tab name" : "Rename tab", text: $tabDraft)
                .textFieldStyle(.roundedBorder)
                .onSubmit(commitTabEdit)
            Button("Save", action: commitTabEdit)
            Button("Cancel") { tabEdit = nil }
        }
        .padding(.horizontal, 8).padding(.bottom, 8)
    }

    private func commitTabEdit() {
        let name = tabDraft.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { tabEdit = nil; return }
        switch tabEdit {
        case .adding: selectedTab = store.addTab(name).id
        case .renaming(let id): store.renameTab(id, name)
        case nil: break
        }
        tabEdit = nil
    }

    // MARK: Note list

    private var noteList: some View {
        let notes = store.notes(in: selectedTab)
        return Group {
            if notes.isEmpty {
                Text("No notes here yet.").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(notes) { note in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            if note.locked { Image(systemName: "lock.fill").font(.caption) }
                            Text(note.title).lineLimit(1)
                        }
                        // Redraw once a minute (not every second) and show minutes, not seconds.
                        TimelineView(.everyMinute) { context in
                            Text(Self.minuteAgo(note.updated, now: context.date))
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        unlockIfPrivate(note, reason: "open a private note") { openNoteID = note.id }
                    }
                    .contextMenu {
                        Button("Delete", role: .destructive) {
                            unlockIfPrivate(note, reason: "delete a private note") { pendingDelete = .note(note.id) }
                        }
                    }
                }
            }
        }
    }

    // "just now" under a minute, otherwise "5 minutes ago", "2 hours ago", "3 days ago"...
    private static func minuteAgo(_ date: Date, now: Date) -> String {
        if now.timeIntervalSince(date) < 60 { return "just now" }
        return RelativeDateTimeFormatter().localizedString(for: date, relativeTo: now)
    }

    // Runs `action` right away for normal notes. For private notes it first asks macOS to check
    // it's you: .deviceOwnerAuthentication = Touch ID, with your Mac password as the fallback.
    // If you cancel or fail, nothing happens.
    private func unlockIfPrivate(_ note: Note, reason: String, action: @escaping () -> Void) {
        guard note.locked else { action(); return }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            NSLog("Notebar unlock unavailable: \(error?.localizedDescription ?? "unknown")")
            return
        }
        // Keep the panel open while the prompt is up: if it closed, macOS would cancel the prompt.
        AppDelegate.setPinned(true)
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, err in
            _ = context   // keep the context alive until macOS answers; freeing it early cancels the prompt
            if let err { NSLog("Notebar unlock failed: \(err.localizedDescription) (code \((err as NSError).code))") }
            // The reply arrives on a background thread; UI state must change on the main thread.
            DispatchQueue.main.async {
                AppDelegate.setPinned(false)
                if success { action() }
            }
        }
    }

    // MARK: Scratch
    // One always-there text area: no list, no titles. Saves as you type, like notes do.

    private var scratchPad: some View {
        TextEditor(text: Binding(get: { store.data.scratch ?? "" }, set: { store.setScratch($0) }))
            .font(.body)
            .scrollContentBackground(.hidden)
            .padding(8)
    }

    // MARK: Editor

    private func editor(_ note: Note) -> some View {
        VStack(spacing: 6) {
            HStack {
                Button { openNoteID = nil } label: { Label("Back", systemImage: "chevron.left") }
                Spacer()
                // Move the note to a different tab.
                Picker("", selection: Binding(
                    get: { note.tabID },
                    set: { store.moveNote(note.id, to: $0) })) {
                    Text("No tab").tag(UUID?.none)
                    ForEach(store.data.tabs) { Text($0.name).tag(Optional($0.id)) }
                }
                .frame(width: 110)
                Toggle(isOn: Binding(get: { note.locked }, set: { store.setPrivate(note.id, $0) })) {
                    Image(systemName: note.locked ? "lock.fill" : "lock.open")
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .help("Private: needs Touch ID or your Mac password to open")
                Button(role: .destructive) {
                    pendingDelete = .note(note.id)
                } label: { Image(systemName: "trash") }
            }
            .buttonStyle(.borderless)
            TextField("Title (optional)", text: Binding(
                get: { note.name ?? "" }, set: { store.updateName(note.id, $0) }))
                .textFieldStyle(.plain)
                .font(.headline)
            Divider()
            // A Binding that reads from and writes straight into the store: every keystroke
            // updates the note, which triggers the store's auto-save.
            TextEditor(text: Binding(get: { note.text }, set: { store.updateText(note.id, $0) }))
                .font(.body)
                .scrollContentBackground(.hidden)
        }
        .padding(8)
    }

    // MARK: Delete confirmation
    // Shown in place of the footer (inline, like the tab-name field, instead of a pop-up alert).

    private var confirmBar: some View {
        HStack {
            Text(confirmMessage).lineLimit(1)
            Spacer()
            Button("Cancel") { pendingDelete = nil }
            Button("Delete", role: .destructive, action: confirmDelete)
                .foregroundStyle(.red)
        }
        .buttonStyle(.borderless)
        .padding(8)
    }

    private var confirmMessage: String {
        switch pendingDelete {
        case .note: return "Delete this note?"
        case .tab(let id):
            let name = store.data.tabs.first { $0.id == id }?.name ?? "tab"
            return "Delete \"\(name)\"? Its notes stay in Notes."
        case nil: return ""
        }
    }

    private func confirmDelete() {
        switch pendingDelete {
        case .note(let id):
            if openNoteID == id { openNoteID = nil }
            store.deleteNote(id)
        case .tab(let id):
            if selectedTab == id { selectedTab = nil }
            store.deleteTab(id)
        case nil: break
        }
        pendingDelete = nil
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            Button {
                showScratch = false
                showCode = false
                openNoteID = store.addNote(tabID: selectedTab).id
            } label: { Label("New note", systemImage: "square.and.pencil") }
            Spacer()
        }
        .buttonStyle(.borderless)
        .padding(8)
    }
}
