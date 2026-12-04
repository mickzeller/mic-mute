import AppKit
import Carbon.HIToolbox

/// The small "press a new shortcut" window.
///
/// It only sees keys typed into it while it has focus, the same way a text field would.
/// No global keyboard access is involved, so this needs no extra permission.
final class HotKeyRecorder: NSObject, NSWindowDelegate {
    private var panel: NSPanel?
    private let comboLabel = NSTextField(labelWithString: "")
    private let hintLabel = NSTextField(labelWithString: "")
    private var candidate: HotKeyCombo?
    private var accept: ((HotKeyCombo) -> Bool)?
    private var onClose: (() -> Void)?

    /// - Parameters:
    ///   - accept: Called with a valid combo once its keys are released. Return false if it couldn't be registered.
    ///   - onClose: Called however the window closes: saved, cancelled, or it lost focus.
    func begin(current: HotKeyCombo, accept: @escaping (HotKeyCombo) -> Bool, onClose: @escaping () -> Void) {
        if let panel {
            panel.makeKeyAndOrderFront(nil)
            return
        }
        self.accept = accept
        self.onClose = onClose
        candidate = nil

        let capture = KeyCaptureView()
        capture.onKeyDown = { [weak self] in self?.keyDown($0) }
        capture.onKeyUp = { [weak self] in self?.save() }
        capture.onFlagsChanged = { [weak self] flags in
            // Key-up events don't arrive while ⌘ is held, so letting go of the modifiers also counts.
            guard let self, let candidate = self.candidate, !flags.contains(candidate.modifiers) else { return }
            self.save()
        }

        let title = NSTextField(labelWithString: "Press a new shortcut")
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        comboLabel.font = .systemFont(ofSize: 30, weight: .medium)
        comboLabel.stringValue = current.label
        hintLabel.font = .systemFont(ofSize: 12)
        showHint("Currently \(current.label). Esc to cancel.")

        let stack = NSStackView(views: [title, comboLabel, hintLabel])
        stack.orientation = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        capture.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: capture.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: capture.centerYAnchor),
        ])

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 150),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = "Change Hotkey"
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.contentView = capture
        panel.delegate = self
        panel.center()
        self.panel = panel

        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(capture)
    }

    private func keyDown(_ event: NSEvent) {
        guard !event.isARepeat else { return }
        let combo = HotKeyCombo(event: event)
        if Int(event.keyCode) == kVK_Escape, combo.modifiers.isEmpty {
            panel?.close()
            return
        }

        comboLabel.stringValue = combo.label
        if combo.isSafeToRecord {
            candidate = combo
            showHint("Release to save")
        } else {
            candidate = nil
            showHint("Include ⌃ or ⌥, or use an F-key", isProblem: true)
        }
    }

    /// Saves on release, not on press, so the new hotkey isn't already held down the moment it goes live.
    private func save() {
        guard let combo = candidate else { return }
        candidate = nil
        if accept?(combo) == true {
            panel?.close()
        } else {
            showHint("macOS wouldn't register that one. Try another.", isProblem: true)
        }
    }

    private func showHint(_ text: String, isProblem: Bool = false) {
        hintLabel.stringValue = text
        hintLabel.textColor = isProblem ? .systemOrange : .secondaryLabelColor
    }

    // The hotkey is suspended while this window is open, so don't let it linger unfocused.
    func windowDidResignKey(_ notification: Notification) {
        panel?.close()
    }

    func windowWillClose(_ notification: Notification) {
        panel?.delegate = nil
        panel = nil
        let finished = onClose
        accept = nil
        onClose = nil
        finished?()
    }
}

private final class KeyCaptureView: NSView {
    var onKeyDown: ((NSEvent) -> Void)?
    var onKeyUp: (() -> Void)?
    var onFlagsChanged: ((NSEvent.ModifierFlags) -> Void)?

    override var acceptsFirstResponder: Bool { true }

    // ⌘ combos arrive here and never reach keyDown.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown, window?.firstResponder === self else {
            return super.performKeyEquivalent(with: event)
        }
        onKeyDown?(event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        onKeyDown?(event)
    }

    override func keyUp(with event: NSEvent) {
        onKeyUp?()
    }

    override func flagsChanged(with event: NSEvent) {
        onFlagsChanged?(event.modifierFlags)
    }
}
