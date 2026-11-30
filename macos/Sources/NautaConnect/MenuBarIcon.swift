import AppKit
import NautaConnectCore

/// Provides the available menu bar symbols and their accessibility labels.
enum MenuBarIcon: String, CaseIterable {
    case home = "house.badge.wifi.fill"
    case globe
    case router = "wifi.router.fill"
    case wifi
    case antenna = "antenna.radiowaves.left.and.right"
    case network
    case cuba

    var label: String {
        switch self {
        case .globe: return L10n.t(.iconGlobe)
        case .home: return L10n.t(.iconHome)
        case .router: return L10n.t(.iconRouter)
        case .wifi: return L10n.t(.iconWiFi)
        case .antenna: return L10n.t(.iconAntenna)
        case .network: return L10n.t(.iconNetwork)
        case .cuba: return L10n.t(.iconCuba)
        }
    }

    var isAvailable: Bool {
        self == .home || self == .cuba || NSImage(systemSymbolName: rawValue, accessibilityDescription: nil) != nil
    }

    func image(size: CGFloat = 18) -> NSImage {
        if self == .cuba {
            let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
                let flag = NSAttributedString(string: "🇨🇺", attributes: [.font: NSFont.systemFont(ofSize: size - 2)])
                let glyph = flag.size()
                flag.draw(at: NSPoint(x: rect.midX - glyph.width / 2, y: rect.midY - glyph.height / 2))
                return true
            }
            image.accessibilityDescription = label
            return image
        }
        let source = NSImage(systemSymbolName: rawValue, accessibilityDescription: label)
            ?? NSImage(systemSymbolName: "house.fill", accessibilityDescription: Self.home.label)
        let symbol = source?.withSymbolConfiguration(.init(pointSize: size - 3, weight: .regular))
            ?? NSImage(size: NSSize(width: size, height: size))
        symbol.isTemplate = true
        return symbol
    }
}
