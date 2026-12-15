import Cocoa
import ViralmarkCore

/// The suggestion bar: a small floating strip under the text being typed, like the row above a
/// phone keyboard. It never takes keyboard focus; clicking a word picks it.
final class SuggestionPanel: NSPanel {
    static let shared = SuggestionPanel()

    /// Called with the index of the suggestion that was clicked.
    var onPick: ((Int) -> Void)?

    private let stack = NSStackView()
    private let background = NSVisualEffectView()

    private init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 200, height: 30),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        background.material = .menu
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 8
        background.layer?.masksToBounds = true

        stack.orientation = .horizontal
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 3, left: 4, bottom: 3, right: 4)
        stack.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            stack.topAnchor.constraint(equalTo: background.topAnchor),
            stack.bottomAnchor.constraint(equalTo: background.bottomAnchor),
        ])
        contentView = background
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Shows the suggestions under `caret` (a rectangle in screen coordinates), with the
    /// highlighted one marked as the one Space or Tab will type.
    func show(_ suggestions: [Suggestion], highlighted: Int, below caret: NSRect) {
        guard !suggestions.isEmpty else { hide(); return }
        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for (i, s) in suggestions.enumerated() {
            if i > 0 {
                let divider = NSBox()
                divider.boxType = .separator
                divider.translatesAutoresizingMaskIntoConstraints = false
                divider.widthAnchor.constraint(equalToConstant: 1).isActive = true
                stack.addArrangedSubview(divider)
            }
            stack.addArrangedSubview(item(s, index: i, isHighlighted: i == highlighted))
        }
        background.layoutSubtreeIfNeeded()
        let size = stack.fittingSize
        let screen = NSScreen.screens.first { $0.frame.contains(caret.origin) } ?? NSScreen.main
        var origin = NSPoint(x: caret.minX, y: caret.minY - size.height - 4)
        if let visible = screen?.visibleFrame {
            // Keep the bar on screen; flip above the text near the bottom edge.
            if origin.y < visible.minY { origin.y = caret.maxY + 4 }
            origin.x = min(max(origin.x, visible.minX + 4), visible.maxX - size.width - 4)
        }
        setFrame(NSRect(origin: origin, size: size), display: true)
        orderFrontRegardless()
    }

    func hide() {
        orderOut(nil)
    }

    private func item(_ s: Suggestion, index: Int, isHighlighted: Bool) -> NSView {
        let title: String
        switch s.kind {
        case .typed where index > 0: title = "“\(s.text)”"   // keep what you typed
        default: title = s.text
        }
        let button = SuggestionButton(title: title, target: self, action: #selector(clicked(_:)))
        button.tag = index
        button.isBordered = false
        let font: NSFont = isHighlighted ? .systemFont(ofSize: 14, weight: .semibold) : .systemFont(ofSize: 14)
        button.font = font
        // The word, then a small number: Control- or Option- with that number picks it.
        let text = NSMutableAttributedString(string: title, attributes: [
            .font: font,
            .foregroundColor: isHighlighted ? NSColor.controlAccentColor : NSColor.labelColor,
        ])
        if index < 5 {
            text.append(NSAttributedString(string: " \(index + 1)", attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular),
                .foregroundColor: NSColor.tertiaryLabelColor,
                .baselineOffset: 1,
            ]))
        }
        button.attributedTitle = text
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 24).isActive = true
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        button.toolTip = index < 5 ? "\(tooltip(for: s)) (Control-\(index + 1) or Option-\(index + 1))" : tooltip(for: s)
        return button
    }

    private func tooltip(for s: Suggestion) -> String {
        switch s.kind {
        case .correction: return "Corrected spelling"
        case .typed: return "Exactly as typed"
        case .completion: return "Finish the word"
        case .prediction: return "Next word"
        case .transliteration: return "Tamil letters for what you typed"
        case .word: return "Word"
        }
    }

    @objc private func clicked(_ sender: NSButton) {
        onPick?(sender.tag)
    }
}

/// A plain text button with comfortable padding that does not take keyboard focus.
private final class SuggestionButton: NSButton {
    override var acceptsFirstResponder: Bool { false }
    override var intrinsicContentSize: NSSize {
        let size = super.intrinsicContentSize
        return NSSize(width: size.width + 16, height: size.height)
    }
}
