import SSHCore
import UIKit

/// The key bar above the keyboard: Esc, Ctrl, Tab, arrows, | ~ / -, and a button that hides
/// the keyboard. Every key is the same size (the person, 2026-12-18: the keys were uneven).
/// Ctrl stays lit until the next key uses it.
@MainActor
final class KeyBarAccessory: UIInputView {
    private weak var session: TerminalSession?
    private var ctrlButton: UIButton?

    init(session: TerminalSession) {
        self.session = session
        super.init(frame: CGRect(x: 0, y: 0, width: 390, height: 44), inputViewStyle: .keyboard)
        allowsSelfSizing = true
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        for key in KeyBarKey.allCases {
            let button = Self.button(title: key.label, accessibility: Self.spoken(key)) { [weak self] in
                self?.session?.press(key)
                self?.refresh()
            }
            if key == .ctrl { ctrlButton = button }
            stack.addArrangedSubview(button)
        }
        let hide = Self.button(title: nil, image: "keyboard.chevron.compact.down", accessibility: "Hide Keyboard") { [weak self] in
            self?.session?.view.resignFirstResponder()
        }
        stack.addArrangedSubview(hide)
        scroll.addSubview(stack)
        addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: 44),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 5),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -5),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor, constant: -10),
        ])
    }

    required init?(coder: NSCoder) { nil }

    /// Lights Ctrl while it waits for its key.
    func refresh() {
        guard let ctrlButton else { return }
        let on = session?.ctrl ?? false
        ctrlButton.configuration = Self.configuration(title: KeyBarKey.ctrl.label, image: nil, lit: on)
    }

    /// One size for every key: the same width, height, corners and font.
    static let keyWidth: CGFloat = 46

    private static func configuration(title: String?, image: String?, lit: Bool = false) -> UIButton.Configuration {
        var configuration: UIButton.Configuration = lit ? .borderedProminent() : .gray()
        configuration.cornerStyle = .medium
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: 2, bottom: 2, trailing: 2)
        if let title {
            var text = AttributedString(title)
            text.font = UIFont.systemFont(ofSize: 15, weight: .medium)
            configuration.attributedTitle = text
        }
        configuration.image = image.flatMap { UIImage(systemName: $0) }
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        configuration.titleLineBreakMode = .byClipping
        return configuration
    }

    private static func button(title: String?, image: String? = nil, accessibility: String, action: @escaping @MainActor () -> Void) -> UIButton {
        let button = UIButton(configuration: configuration(title: title, image: image), primaryAction: UIAction { _ in action() })
        button.accessibilityLabel = accessibility
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: keyWidth).isActive = true
        return button
    }

    private static func spoken(_ key: KeyBarKey) -> String {
        switch key {
        case .esc: "Escape"
        case .ctrl: "Control"
        case .tab: "Tab"
        case .left: "Left Arrow"
        case .up: "Up Arrow"
        case .down: "Down Arrow"
        case .right: "Right Arrow"
        case .pipe: "Pipe"
        case .tilde: "Tilde"
        case .slash: "Slash"
        case .dash: "Dash"
        }
    }
}
