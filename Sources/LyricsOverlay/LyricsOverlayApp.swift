import AppKit

/// Plain AppKit entry point. There's no SwiftUI `App` or `MenuBarExtra`: a SwiftUI menu
/// re-renders every time the lyrics change, which closed and flickered the menu.
@main
enum LyricsOverlayMain {
    static func main() {
        MainActor.assumeIsolated {
            let app = NSApplication.shared
            let delegate = AppDelegate()
            app.delegate = delegate
            // No Dock icon (Info.plist also sets LSUIElement).
            app.setActivationPolicy(.accessory)
            withExtendedLifetime(delegate) {
                app.run()
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var settings: OverlaySettings?
    private var lyrics: LyricsController?
    private var panelController: PanelController?
    private var statusMenu: StatusMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.start()
        let settings = OverlaySettings()
        let lyrics = LyricsController(settings: settings)
        self.settings = settings
        self.lyrics = lyrics
        panelController = PanelController(lyrics: lyrics, settings: settings)
        statusMenu = StatusMenu(lyrics: lyrics, settings: settings)
        lyrics.start()
    }
}

/// The menu bar icon and its menu. The menu is built fresh each time it opens and
/// never changes while it's open, so it can't flicker or lose a click while lyrics play.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let lyrics: LyricsController
    private let settings: OverlaySettings

    init(lyrics: LyricsController, settings: OverlaySettings) {
        self.lyrics = lyrics
        self.settings = settings
        super.init()
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "quote.bubble", accessibilityDescription: "Lyrics Overlay")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Lyrics Overlay"
        }
        menu.autoenablesItems = false
        menu.delegate = self
        statusItem.menu = menu
    }

    nonisolated func menuNeedsUpdate(_ menu: NSMenu) {
        MainActor.assumeIsolated { rebuild() }
    }

    private func rebuild() {
        menu.removeAllItems()

        // What's playing
        if let track = lyrics.track {
            menu.addItem(info(Self.shorten("\(track.title) — \(track.artist)")))
            menu.addItem(info(statusLine))
        } else {
            menu.addItem(info(lyrics.playback == .notRunning ? "\(lyrics.activeSourceName) isn't open" : "Nothing playing"))
        }
        if lyrics.needsPermission || (lyrics.permissionStatus != nil && lyrics.permissionStatus != 0) {
            menu.addItem(ActionItem("Allow Access to Music…") { [lyrics] in lyrics.requestPermission() })
        }

        menu.addItem(.separator())

        // Player (Apple Music or Cider)
        menu.addItem(playerMenu())

        menu.addItem(.separator())

        // Showing the lyrics
        menu.addItem(toggle("Show Lyrics", settings.isVisible) { [settings] in settings.isVisible.toggle() })
        menu.addItem(toggle("Hide When Paused", settings.autoHideWhenPaused) { [settings] in settings.autoHideWhenPaused.toggle() })
        menu.addItem(toggle("Show Next Line", settings.showNextLine) { [settings] in settings.showNextLine.toggle() })
        menu.addItem(submenu("Text Size", OverlaySettings.TextSize.allCases.map { size in
            toggle(size.label, settings.textSize == size) { [settings] in settings.textSize = size }
        }))
        menu.addItem(submenu("Style", OverlaySettings.Style.allCases.map { style in
            toggle(style.label, settings.style == style) { [settings] in settings.style = style }
        }))

        menu.addItem(.separator())

        // Timing
        let hasTrack = lyrics.track != nil
        let timing = submenu("Lyrics Timing", [
            ActionItem("Show Lines 0.5s Earlier") { [lyrics] in lyrics.nudge(by: 0.5) },
            ActionItem("Show Lines 0.5s Later") { [lyrics] in lyrics.nudge(by: -0.5) },
            ActionItem("Reset Timing", enabled: lyrics.trackOffset != 0) { [lyrics] in lyrics.resetNudge() },
            .separator(),
            info(offsetLabel),
        ])
        timing.isEnabled = hasTrack
        menu.addItem(timing)
        menu.addItem(ActionItem("Reload Lyrics", enabled: hasTrack) { [lyrics] in lyrics.reloadLyrics() })

        menu.addItem(.separator())

        // Position
        menu.addItem(toggle("Lock Position", settings.clickThrough) { [settings] in settings.clickThrough.toggle() })
        menu.addItem(ActionItem("Move to Top Right") { [settings] in settings.resetPositionToken += 1 })

        menu.addItem(.separator())

        menu.addItem(toggle("Open at Login", settings.openAtLogin) { [settings] in settings.openAtLogin.toggle() })
        menu.addItem(submenu("Troubleshooting", [
            ActionItem("Open Log File") { NSWorkspace.shared.open(Log.url) },
            ActionItem("Clear Lyrics Cache") { [lyrics] in lyrics.clearCache() },
            ActionItem("Open Automation Settings") { [lyrics] in lyrics.openAutomationSettings() },
        ]))
        let quit = ActionItem("Quit Lyrics Overlay") { NSApp.terminate(nil) }
        quit.keyEquivalent = "q"
        menu.addItem(quit)
    }

    // MARK: Player

    private func playerMenu() -> NSMenuItem {
        var items: [NSMenuItem] = PlayerChoice.allCases.map { choice in
            toggle(choice.label, settings.player == choice) { [lyrics] in lyrics.setPlayer(choice) }
        }
        items.append(.separator())
        items.append(info("Following: \(lyrics.activeSourceName)"))
        if let code = lyrics.ciderError {
            items.append(info(LyricsController.describeCider(code).title))
        }
        items.append(ActionItem("Cider App Token…") { [weak self] in self?.askForCiderToken() })
        return submenu("Player", items)
    }

    /// A small prompt for Cider's optional API token. Leave it empty if Cider
    /// doesn't ask for one.
    private func askForCiderToken() {
        let alert = NSAlert()
        alert.messageText = "Cider App Token"
        alert.informativeText = "Only needed if Cider requires one. Make it in Cider > Settings > Connectivity > Manage External Application Access, then paste it here. Leave empty to send no token."
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = settings.ciderToken
        field.placeholderString = "No token"
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            lyrics.setCiderToken(field.stringValue)
        }
    }

    // MARK: Helpers

    private func info(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func toggle(_ title: String, _ isOn: Bool, _ handler: @escaping () -> Void) -> NSMenuItem {
        let item = ActionItem(title, handler: handler)
        item.state = isOn ? .on : .off
        return item
    }

    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu(title: title)
        sub.autoenablesItems = false
        for child in items { sub.addItem(child) }
        item.submenu = sub
        return item
    }

    private static func shorten(_ text: String, max: Int = 48) -> String {
        text.count <= max ? text : String(text.prefix(max - 1)) + "…"
    }

    private var statusLine: String {
        guard let source = lyrics.source, lyrics.status == .synced || lyrics.status == .estimated else {
            return lyrics.status.label
        }
        return "\(lyrics.status.label) from \(source)"
    }

    private var offsetLabel: String {
        let value = lyrics.trackOffset
        if value == 0 { return "No adjustment for this song" }
        let amount = String(format: "%.1f", abs(value))
        return "This song: \(amount)s \(value > 0 ? "earlier" : "later")"
    }
}

/// A menu item that runs a closure.
final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, enabled: Bool = true, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
        isEnabled = enabled
    }

    required init(coder: NSCoder) {
        fatalError("not used")
    }

    @objc private func run() {
        handler()
    }
}
