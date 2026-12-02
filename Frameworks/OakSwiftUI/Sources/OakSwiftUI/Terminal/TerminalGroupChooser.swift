import AppKit

/// Shown in an empty terminal panel: what to open, a single terminal or one of the terminal groups, with
/// the default (what ⌃` opens) highlighted so Return opens it, and a link to edit the groups.
@MainActor
final class TerminalGroupChooser: NSView {
    /// nil for a single terminal, else the index into the group names given to `update`.
    var onChoose: ((Int?) -> Void)?
    var onEditGroups: (() -> Void)?

    private let heading = NSTextField(labelWithString: "Open the terminal with:")
    private var buttons: [NSButton] = []
    private let editButton = NSButton(title: "Edit Groups…", target: nil, action: nil)

    // Laid out by frames, like the rest of the panel: the panel is created at almost no width, and
    // constraints (as a stack view's) that cannot fit would be broken, which TextMate treats as a crash.
    override init(frame: NSRect) {
        super.init(frame: frame)
        heading.alignment = .center
        editButton.isBordered = false
        editButton.target = self
        editButton.action = #selector(editGroups)
        editButton.contentTintColor = .linkColor
        for view in [heading, editButton] {
            view.translatesAutoresizingMaskIntoConstraints = true
            addSubview(view)
        }
        update(groups: [], defaultIndex: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }

    /// Centred rows: the heading, the buttons side by side, wrapped onto more rows as the width needs (a side
    /// panel is narrow), then the link. A button wider than the panel is shortened, its title truncated.
    override func layout() {
        super.layout()
        let margin: CGFloat = 8, spacing: CGFloat = 8, rowSpacing: CGFloat = 10
        let available = max(0, bounds.width - 2 * margin)
        let headingSize = heading.fittingSize, editSize = editButton.fittingSize
        var rows: [[(button: NSButton, size: NSSize)]] = [[]]
        var rowWidth: CGFloat = 0
        for button in buttons {
            var size = button.fittingSize
            size.width = min(size.width, available)
            if !rows[rows.count - 1].isEmpty && rowWidth + spacing + size.width > available {
                rows.append([])
                rowWidth = 0
            }
            rowWidth += (rows[rows.count - 1].isEmpty ? 0 : spacing) + size.width
            rows[rows.count - 1].append((button, size))
        }
        let rowHeights = rows.map { $0.map(\.size.height).max() ?? 0 }
        let total = headingSize.height + rowSpacing + rowHeights.reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1)) + rowSpacing + editSize.height
        var y = max(0, (bounds.height - total) / 2)
        func centred(_ width: CGFloat) -> CGFloat { (bounds.width - width) / 2 }
        heading.frame = NSRect(x: centred(min(headingSize.width, available)), y: y, width: min(headingSize.width, available), height: headingSize.height)
        y += headingSize.height + rowSpacing
        for (row, height) in zip(rows, rowHeights) {
            let width = row.map(\.size.width).reduce(0, +) + spacing * CGFloat(max(0, row.count - 1))
            var x = centred(width)
            for (button, size) in row {
                button.frame = NSRect(x: x, y: y + (height - size.height) / 2, width: size.width, height: size.height)
                x += size.width + spacing
            }
            y += height + spacing
        }
        y += rowSpacing - spacing
        editButton.frame = NSRect(x: centred(editSize.width), y: y, width: editSize.width, height: editSize.height)
    }

    func update(groups: [String], defaultIndex: Int?) {
        for button in buttons { button.removeFromSuperview() }
        buttons = (["Single terminal"] + groups).enumerated().map { index, title in
            let button = NSButton(title: title, target: self, action: #selector(choose(_:)))
            button.translatesAutoresizingMaskIntoConstraints = true
            button.tag = index - 1 // -1 for a single terminal
            let isDefault = defaultIndex.map { $0 + 1 == index } ?? (index == 0)
            button.keyEquivalent = isDefault ? "\r" : "" // the default button: highlighted, Return opens it
            addSubview(button)
            return button
        }
        needsLayout = true
    }

    var headingColor: NSColor? {
        get { heading.textColor }
        set { heading.textColor = newValue }
    }

    /// The buttons' titles, in order; the default's ends in " (default)". For tests.
    var choiceTitles: [String] {
        buttons.map { $0.keyEquivalent == "\r" ? "\($0.title) (default)" : $0.title }
    }

    /// Clicks the button with this title, as a click would. For tests.
    func click(_ title: String) {
        buttons.first { $0.title == title }?.performClick(nil)
    }

    /// Return, as the default button's key equivalent. For tests.
    func chooseDefault() {
        buttons.first { $0.keyEquivalent == "\r" }?.performClick(nil)
    }

    @objc private func choose(_ sender: NSButton) {
        onChoose?(sender.tag < 0 ? nil : sender.tag)
    }

    @objc private func editGroups() { onEditGroups?() }
}
