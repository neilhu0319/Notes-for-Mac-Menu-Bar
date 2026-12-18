import SwiftUI

@main
struct MenubarNotesApp: App {
    // The menu bar icon and panel live in AppDelegate (AppKit), not in a SwiftUI scene.
    // SwiftUI's MenuBarExtra closes its panel whenever it loses focus, and that close
    // cancels the Touch ID / password prompt for private notes. An NSPopover we own can
    // be told to stay open while the prompt is up.
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings { EmptyView() }   // an App needs at least one scene; this one never shows
    }
}

extension Notification.Name {
    static let notebarWillOpen = Notification.Name("notebarWillOpen")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    // Lets ContentView keep the panel open during an unlock via AppDelegate.setPinned(_:).
    static private(set) weak var shared: AppDelegate?

    private let store = NotesStore()
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var pinned = false
    private var clickMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        // We decide when the panel closes (see clickMonitor), instead of NSPopover's .transient,
        // which stopped noticing outside clicks after the password prompt had taken focus.
        popover.behavior = .applicationDefined
        // Give the popover its real size up front. Without it, the popover is placed while it's
        // still 0x0, then grows into place and gets pushed up over the menu bar.
        popover.contentSize = NSSize(width: 360, height: 440)
        popover.contentViewController = NSHostingController(
            rootView: ContentView().environmentObject(store))

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "note.text", accessibilityDescription: "Notes")
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel)

        // A global monitor sees clicks that go to OTHER apps (desktop, other windows), i.e. clicks
        // outside the panel. Clicks on our own icon or panel don't reach it. Mouse-only monitors
        // need no extra permissions.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, self.popover.isShown, !self.pinned else { return }
            self.popover.performClose(nil)
        }
    }

    @objc private func togglePanel() {
        if popover.isShown { popover.performClose(nil); return }
        guard let button = statusItem.button else { return }
        NotificationCenter.default.post(name: .notebarWillOpen, object: nil)   // ContentView resets to Scratch
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }

    // While pinned, clicking the password prompt (which belongs to another process, so the click
    // monitor sees it) doesn't close the panel, and so doesn't cancel the prompt.
    static func setPinned(_ pinned: Bool) {
        guard let shared else { return }
        shared.pinned = pinned
        // When the prompt goes away, take focus back. Otherwise the panel keeps drawing its
        // controls in the grey "inactive window" style (an ON switch looks OFF) and typing
        // doesn't reach the note until you click into it.
        if !pinned {
            NSApp.activate(ignoringOtherApps: true)
            shared.popover.contentViewController?.view.window?.makeKey()
        }
    }
}
