import SwiftUI

@main
struct MenubarNotesApp: App {
    // @StateObject: created once and kept alive for the app's whole life.
    @StateObject private var store = NotesStore()

    var body: some Scene {
        // MenuBarExtra puts an icon in the top menu bar. `.window` style makes clicking it
        // open a small panel with real SwiftUI views (instead of a plain dropdown menu).
        MenuBarExtra("Notes", systemImage: "note.text") {
            ContentView()
                .environmentObject(store)
        }
        .menuBarExtraStyle(.window)
    }
}
