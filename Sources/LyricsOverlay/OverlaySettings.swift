import AppKit
import ServiceManagement

@MainActor
final class OverlaySettings: ObservableObject {
    enum Style: String, CaseIterable, Identifiable {
        case glass, frosted, clear
        var id: String { rawValue }
        var label: String {
            switch self {
            case .glass: return "Liquid Glass"
            case .frosted: return "Frosted"
            case .clear: return "Text Only"
            }
        }
    }

    enum TextSize: String, CaseIterable, Identifiable {
        case small, medium, large
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
        /// The current line. The next line scales with it.
        var current: CGFloat {
            switch self {
            case .small: return 15
            case .medium: return 18
            case .large: return 22
            }
        }
        var next: CGFloat { (current * 0.78).rounded() }
    }

    private let defaults = UserDefaults.standard

    @Published var style: Style { didSet { defaults.set(style.rawValue, forKey: "style") } }
    @Published var textSize: TextSize { didSet { defaults.set(textSize.rawValue, forKey: "textSize") } }
    @Published var isVisible: Bool { didSet { defaults.set(isVisible, forKey: "isVisible") } }
    @Published var showNextLine: Bool { didSet { defaults.set(showNextLine, forKey: "showNextLine") } }
    /// On by default: the card fades out when Music pauses or stops, and back in when it plays.
    @Published var autoHideWhenPaused: Bool { didSet { defaults.set(autoHideWhenPaused, forKey: "autoHideWhenPaused") } }
    /// On: clicks pass straight through the overlay. Off: you can drag it around.
    @Published var clickThrough: Bool { didSet { defaults.set(clickThrough, forKey: "clickThrough") } }
    /// Which player to read lyrics timing from. Automatic picks whichever is playing.
    @Published var player: PlayerChoice { didSet { defaults.set(player.rawValue, forKey: "player") } }
    /// Cider's optional API token (Cider > Settings > Connectivity > Manage External
    /// Application Access). Empty means "send no token". CiderBridge reads it straight
    /// from UserDefaults on its background queue.
    /// GUESS/TODO: kept in UserDefaults for now; it's only a local-API token, but it
    /// could move to the Keychain.
    @Published var ciderToken: String { didSet { defaults.set(ciderToken, forKey: CiderBridge.tokenDefaultsKey) } }
    /// Bumped by "Move Back to Top Right".
    @Published var resetPositionToken = 0

    init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: [
            "style": Style.glass.rawValue,
            "textSize": TextSize.medium.rawValue,
            "isVisible": true,
            "showNextLine": true,
            "autoHideWhenPaused": true,
            "clickThrough": true,
            "player": PlayerChoice.auto.rawValue,
        ])
        style = Style(rawValue: defaults.string(forKey: "style") ?? "") ?? .glass
        textSize = TextSize(rawValue: defaults.string(forKey: "textSize") ?? "") ?? .medium
        isVisible = defaults.bool(forKey: "isVisible")
        showNextLine = defaults.bool(forKey: "showNextLine")
        autoHideWhenPaused = defaults.bool(forKey: "autoHideWhenPaused")
        clickThrough = defaults.bool(forKey: "clickThrough")
        player = PlayerChoice(rawValue: defaults.string(forKey: "player") ?? "") ?? .auto
        ciderToken = defaults.string(forKey: CiderBridge.tokenDefaultsKey) ?? ""
    }

    // MARK: Position, stored as the gap from the top-right corner of the screen

    var savedInset: CGPoint? {
        get {
            guard defaults.object(forKey: "insetX") != nil else { return nil }
            return CGPoint(x: defaults.double(forKey: "insetX"), y: defaults.double(forKey: "insetY"))
        }
        set {
            if let newValue {
                defaults.set(Double(newValue.x), forKey: "insetX")
                defaults.set(Double(newValue.y), forKey: "insetY")
            } else {
                defaults.removeObject(forKey: "insetX")
                defaults.removeObject(forKey: "insetY")
            }
        }
    }

    // MARK: Per-song timing nudges (seconds, positive shows lyrics earlier)

    func offset(for key: String) -> Double {
        (defaults.dictionary(forKey: "offsets") as? [String: Double])?[key] ?? 0
    }

    func setOffset(_ value: Double, for key: String) {
        var all = (defaults.dictionary(forKey: "offsets") as? [String: Double]) ?? [:]
        all[key] = abs(value) < 0.01 ? nil : value
        defaults.set(all, forKey: "offsets")
    }

    // MARK: Open at login

    var openAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                NSLog("Lyrics Overlay: couldn't change login item: \(error)")
            }
        }
    }
}
