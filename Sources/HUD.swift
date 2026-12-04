import AppKit

/// The brief on-screen confirmation when the mic toggles. Shows over fullscreen apps,
/// where the menu bar icon is hidden.
final class HUD {
    private static let size = NSSize(width: 160, height: 160)
    private static let visibleFor: TimeInterval = 1.1

    private let panel: NSPanel
    private let icon = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var generation = 0

    init() {
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: HUD.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.alphaValue = 0

        let backdrop = NSVisualEffectView()
        backdrop.material = .hudWindow
        backdrop.blendingMode = .behindWindow
        backdrop.state = .active
        backdrop.appearance = NSAppearance(named: .vibrantDark)
        backdrop.maskImage = HUD.roundedMask(radius: 22)

        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.textColor = .labelColor
        label.alignment = .center

        let stack = NSStackView(views: [icon, label])
        stack.orientation = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
        ])
        panel.contentView = backdrop
    }

    func show(_ state: MicState) {
        let symbol: String
        let tint: NSColor
        switch state {
        case .live:
            (symbol, tint, label.stringValue) = ("mic.fill", .labelColor, "Mic On")
        case .muted:
            (symbol, tint, label.stringValue) = ("mic.slash.fill", .systemRed, "Muted")
        case .mutedWithGaps:
            (symbol, tint, label.stringValue) = ("exclamationmark.triangle.fill", .systemOrange, "Not Fully Muted")
        }

        let config = NSImage.SymbolConfiguration(pointSize: 54, weight: .medium)
        if let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            // Animates the slash on/off when toggling while the HUD is still up.
            icon.setSymbolImage(image, contentTransition: .replace)
        }
        icon.contentTintColor = tint

        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.midX - HUD.size.width / 2, y: frame.minY + 120))
        }

        generation += 1
        let shown = generation
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            panel.animator().alphaValue = 1
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + HUD.visibleFor) { [weak self] in
            // A newer show() owns the panel now; let it handle the fade.
            guard let self, self.generation == shown else { return }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.35
                self.panel.animator().alphaValue = 0
            }, completionHandler: {
                if self.generation == shown { self.panel.orderOut(nil) }
            })
        }
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}
