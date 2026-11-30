import AppKit
import NautaConnectCore

/// Draws the NautaConnect glyph (the curved "N" from assets/icon.svg) as a
/// template image so it adapts to light/dark menu bars automatically.
enum MenuBarIcon: String, CaseIterable {
    case nauta
    case globe
    case home = "house.badge.wifi.fill"
    case router = "wifi.router.fill"
    case wifi
    case antenna = "antenna.radiowaves.left.and.right"
    case network
    case cuba

    var label: String {
        switch self {
        case .nauta: return "NautaConnect"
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
        self == .nauta || self == .cuba || NSImage(systemSymbolName: rawValue, accessibilityDescription: nil) != nil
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
        if self != .nauta,
           let symbol = NSImage(systemSymbolName: rawValue, accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: size - 3, weight: .regular)) {
            symbol.isTemplate = true
            return symbol
        }
        return Self.nautaImage(size: size)
    }

    private static func nautaImage(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            // Original SVG path: M20 80 L20 20 C50 20 50 80 80 80 L80 20 (viewBox 100).
            let s = rect.width / 100
            func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x * s, y: y * s) }

            let path = NSBezierPath()
            path.move(to: p(20, 80))
            path.line(to: p(20, 20))
            path.curve(to: p(80, 80), controlPoint1: p(50, 20), controlPoint2: p(50, 80))
            path.line(to: p(80, 20))
            path.lineWidth = 14 * s
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            NSColor.black.setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}
