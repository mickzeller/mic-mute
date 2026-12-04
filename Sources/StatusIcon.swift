import AppKit

enum MicState {
    case live
    case muted
    /// We tried to mute, but can't vouch for every input device being silent.
    case mutedWithGaps
}

/// Menu bar artwork. Live is a plain template glyph that blends in with the system icons;
/// muted is a white glyph on a colored pill, like the system's own privacy indicators.
enum StatusIcon {
    // Same canvas for every state so the menu bar doesn't shuffle on toggle.
    private static let canvas = NSSize(width: 28, height: 18)

    static func image(for state: MicState) -> NSImage {
        switch state {
        case .live:
            return glyphOnly("mic.fill")
        case .muted:
            return pill("mic.slash.fill", color: .systemRed, glyphColors: [.white])
        case .mutedWithGaps:
            // Two colors so the exclamation mark shows through instead of filling in solid white.
            return pill("exclamationmark.triangle.fill", color: .systemOrange, glyphColors: [.systemOrange, .white])
        }
    }

    static func emoji(for state: MicState) -> String {
        switch state {
        case .live: return "🎙️"
        case .muted: return "🤫"
        case .mutedWithGaps: return "⚠️"
        }
    }

    static func description(for state: MicState) -> String {
        switch state {
        case .live: return "Microphone live"
        case .muted: return "Microphone muted"
        case .mutedWithGaps: return "Not fully muted: an input device may still be live"
        }
    }

    private static func glyphOnly(_ symbol: String) -> NSImage {
        let image = NSImage(size: canvas, flipped: false) { rect in
            draw(symbol, in: rect, config: .init(pointSize: 14, weight: .medium))
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func pill(_ symbol: String, color: NSColor, glyphColors: [NSColor]) -> NSImage {
        let image = NSImage(size: canvas, flipped: false) { rect in
            color.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
            let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
                .applying(.init(paletteColors: glyphColors))
            draw(symbol, in: rect, config: config)
            return true
        }
        image.isTemplate = false
        return image
    }

    private static func draw(_ symbol: String, in rect: NSRect, config: NSImage.SymbolConfiguration) {
        guard let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return }
        let size = glyph.size
        glyph.draw(in: NSRect(
            x: rect.midX - size.width / 2,
            y: rect.midY - size.height / 2,
            width: size.width,
            height: size.height
        ))
    }
}
