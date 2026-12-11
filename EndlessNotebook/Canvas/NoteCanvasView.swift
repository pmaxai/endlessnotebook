import UIKit
import PencilKit

/// The scrolling page. PencilKit draws the ink; text blocks and photos live in `itemsLayer`,
/// which sits beneath the ink so handwriting can go over them.
final class NoteCanvasView: PKCanvasView {
    /// Holds photos and text, in content coordinates (page position × scale).
    let itemsLayer = UIView()
    let photoLayer = UIView()
    let textLayer = UIView()

    /// Called after every layout pass, e.g. to react to a new width.
    var onLayout: (() -> Void)?
    /// Called when the view enters or leaves a window.
    var onWindowChange: (() -> Void)?

    private let selectionLayer = CAShapeLayer()
    private var interactiveLayers: [UIView] = []

    override init(frame: CGRect) {
        super.init(frame: frame)

        itemsLayer.backgroundColor = .clear
        itemsLayer.isUserInteractionEnabled = false
        for layerView in [photoLayer, textLayer] {
            layerView.backgroundColor = .clear
            layerView.frame = itemsLayer.bounds
            layerView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            itemsLayer.addSubview(layerView)
        }
        insertSubview(itemsLayer, at: 0)

        selectionLayer.fillColor = UIColor.systemBlue.withAlphaComponent(0.08).cgColor
        selectionLayer.strokeColor = UIColor.systemBlue.cgColor
        selectionLayer.lineWidth = 1.5
        selectionLayer.lineDashPattern = [6, 4]
        selectionLayer.zPosition = 10
        selectionLayer.isHidden = true
        layer.addSublayer(selectionLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Keep text and photos underneath PencilKit's ink.
        if subviews.first !== itemsLayer {
            sendSubviewToBack(itemsLayer)
        }
        onLayout?()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        onWindowChange?()
    }

    /// Lets touches reach text blocks and photos for the given tool; with the pen they go to the ink.
    func setInteraction(for tool: PageTool) {
        switch tool {
        case .pen:
            interactiveLayers = []
        case .text:
            interactiveLayers = [textLayer, photoLayer]
        case .photo:
            interactiveLayers = [photoLayer]
        }
        itemsLayer.isUserInteractionEnabled = tool != .pen
        textLayer.isUserInteractionEnabled = tool == .text
        photoLayer.isUserInteractionEnabled = tool != .pen
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        // PencilKit's own views sit above the items layer, so ask the items first.
        for layerView in interactiveLayers {
            let local = layerView.convert(point, from: self)
            if let hit = layerView.hitTest(local, with: event), hit !== layerView {
                return hit
            }
        }
        return super.hitTest(point, with: event)
    }

    // MARK: - Photo area selection

    /// Shows the dashed photo area at `rect` (content coordinates).
    func showSelection(_ rect: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionLayer.path = UIBezierPath(roundedRect: rect, cornerRadius: 4).cgPath
        selectionLayer.isHidden = false
        CATransaction.commit()
    }

    func hideSelection() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionLayer.isHidden = true
        selectionLayer.path = nil
        CATransaction.commit()
    }
}

/// Typed text on the page.
final class TextBlockView: UITextView {
    let blockID: UUID

    init(blockID: UUID) {
        self.blockID = blockID
        super.init(frame: .zero, textContainer: nil)
        backgroundColor = .clear
        isScrollEnabled = false
        textContainerInset = .zero
        textContainer.lineFragmentPadding = 0
        textColor = .black
        tintColor = .systemBlue
        overrideUserInterfaceStyle = .light
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}

extension UIView {
    /// The closest view controller in the responder chain, used to present pickers.
    var nearestViewController: UIViewController? {
        var responder: UIResponder? = self
        while let current = responder {
            if let controller = current as? UIViewController {
                return controller
            }
            responder = current.next
        }
        return nil
    }
}
