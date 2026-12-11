import UIKit
import PencilKit
import PhotosUI

/// Runs one note's page: tools, ink, text blocks, photos and autosave.
@MainActor
final class NotePageController: NSObject, ObservableObject {
    /// The active tool. Changing it reconfigures what touches do.
    @Published var tool: PageTool = .pen {
        didSet { applyTool() }
    }
    /// True while the page has no ink, photo or typed text.
    @Published private(set) var isEmpty = true

    let canvasView = NoteCanvasView(frame: .zero)
    private(set) var note: Note

    private let store: NotebookStore
    private let toolPicker = PKToolPicker()
    private var textViews: [UUID: TextBlockView] = [:]
    private var photoViews: [UUID: UIImageView] = [:]

    private var lastLayoutSize: CGSize = .zero
    private var isLoadingDrawing = false
    private var hasUnsavedChanges = false
    private var drawingChanged = false
    private var saveTask: Task<Void, Never>?

    private var pendingPhotoArea: PageRect?
    private var photoDragStart: CGPoint?
    private var scrollTouchesBeforePhotoMode = 1

    private lazy var textTap: UITapGestureRecognizer = {
        let recognizer = UITapGestureRecognizer(target: self, action: #selector(handleTextTap(_:)))
        recognizer.delegate = self
        return recognizer
    }()

    private lazy var photoDrag: UIPanGestureRecognizer = {
        let recognizer = UIPanGestureRecognizer(target: self, action: #selector(handlePhotoDrag(_:)))
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = self
        return recognizer
    }()

    init(noteID: UUID, store: NotebookStore) {
        self.store = store
        self.note = store.note(id: noteID) ?? Note(pageWidth: store.newPageWidth)
        super.init()
        configureCanvas()
        loadContent()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardDidShow(_:)),
            name: UIResponder.keyboardDidShowNotification,
            object: nil
        )
    }

    // MARK: - Lifecycle

    /// Call when the page appears: restores the tool picker and first responder.
    func activate() {
        applyTool()
    }

    /// Writes pending changes to disk now.
    func flush() {
        saveTask?.cancel()
        saveTask = nil
        guard hasUnsavedChanges else { return }
        hasUnsavedChanges = false

        note.hasInk = !canvasView.drawing.strokes.isEmpty
        note.updatedAt = Date()
        let drawingData = drawingChanged ? canvasView.drawing.dataRepresentation() : nil
        drawingChanged = false
        store.save(note, drawingData: drawingData)
    }

    // MARK: - Setup

    private func configureCanvas() {
        canvasView.delegate = self
        canvasView.drawingPolicy = .default
        canvasView.backgroundColor = .clear
        canvasView.isOpaque = false
        canvasView.overrideUserInterfaceStyle = .light
        canvasView.alwaysBounceVertical = true
        canvasView.showsHorizontalScrollIndicator = false
        canvasView.keyboardDismissMode = .interactive

        canvasView.onLayout = { [weak self] in
            self?.canvasDidLayout()
        }
        canvasView.onWindowChange = { [weak self] in
            self?.applyTool()
        }

        canvasView.addGestureRecognizer(textTap)
        canvasView.addGestureRecognizer(photoDrag)

        // The page is always white paper, so show the colour swatches as they look on it.
        toolPicker.colorUserInterfaceStyle = .light
        toolPicker.addObserver(canvasView)
        toolPicker.addObserver(self)
        applyTool()
    }

    private func loadContent() {
        let data = store.drawingData(for: note.id)
        if !data.isEmpty, let drawing = try? PKDrawing(data: data) {
            isLoadingDrawing = true
            canvasView.drawing = drawing
            isLoadingDrawing = false
        }

        // Blocks left empty by an interrupted edit are dropped.
        note.textBlocks.removeAll { $0.isBlank }
        for block in note.textBlocks {
            addTextView(for: block)
        }
        for photo in note.photos {
            addPhotoView(for: photo, image: nil)
        }
        refreshEmptiness()
    }

    // MARK: - Tools

    private func applyTool() {
        let isPen = tool == .pen
        canvasView.drawingGestureRecognizer.isEnabled = isPen
        textTap.isEnabled = tool == .text
        photoDrag.isEnabled = tool == .photo
        canvasView.setInteraction(for: tool)

        // With the photo tool one finger drags an area, so scrolling takes two fingers.
        let pan = canvasView.panGestureRecognizer
        if tool == .photo {
            if pan.minimumNumberOfTouches != 2 {
                scrollTouchesBeforePhotoMode = pan.minimumNumberOfTouches
                pan.minimumNumberOfTouches = 2
            }
        } else if pan.minimumNumberOfTouches == 2 && scrollTouchesBeforePhotoMode != 2 {
            pan.minimumNumberOfTouches = scrollTouchesBeforePhotoMode
        }

        if tool != .text {
            canvasView.endEditing(true)
        }
        if tool != .photo {
            cancelPhotoArea()
        }

        if isPen {
            toolPicker.setVisible(true, forFirstResponder: canvasView)
            if canvasView.window != nil && !canvasView.isFirstResponder {
                canvasView.becomeFirstResponder()
            }
        } else {
            toolPicker.setVisible(false, forFirstResponder: canvasView)
            if canvasView.isFirstResponder {
                canvasView.resignFirstResponder()
            }
        }
    }

    // MARK: - Geometry

    private var scale: CGFloat {
        CGFloat(PageGeometry.scale(viewWidth: Double(canvasView.bounds.width), pageWidth: note.pageWidth))
    }

    private func canvasDidLayout() {
        let size = canvasView.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        if abs(size.width - lastLayoutSize.width) > 0.5 {
            lastLayoutSize = size
            applyScale()
        } else if abs(size.height - lastLayoutSize.height) > 0.5 {
            lastLayoutSize = size
            updateContentSize()
        }
    }

    private func applyScale() {
        let scale = self.scale
        canvasView.minimumZoomScale = scale
        canvasView.maximumZoomScale = scale
        if abs(canvasView.zoomScale - scale) > 0.0001 {
            canvasView.zoomScale = scale
        }

        let inset = CGFloat(PageGeometry.horizontalInset(
            viewWidth: Double(canvasView.bounds.width),
            pageWidth: note.pageWidth,
            scale: Double(scale)
        ))
        canvasView.contentInset.left = inset
        canvasView.contentInset.right = inset

        layoutAllItems()
        updateContentSize()
        canvasView.contentOffset.x = -canvasView.adjustedContentInset.left
    }

    /// Grows or shrinks the page so free space always remains below the lowest content.
    private func updateContentSize() {
        let scale = self.scale
        guard scale > 0 else { return }
        let inkBounds = canvasView.drawing.bounds
        let inkMaxY = (inkBounds.isNull || inkBounds.isInfinite) ? 0 : Double(inkBounds.maxY)
        let contentMaxY = max(inkMaxY, note.itemsMaxY)
        let visibleHeight = Double(canvasView.bounds.height / scale)
        let pageHeight = PageGeometry.pageHeight(contentMaxY: contentMaxY, visibleHeight: visibleHeight)

        let size = CGSize(width: CGFloat(note.pageWidth) * scale, height: CGFloat(pageHeight) * scale)
        if canvasView.contentSize != size {
            canvasView.contentSize = size
        }
        canvasView.itemsLayer.frame = CGRect(origin: .zero, size: size)
    }

    private func layoutAllItems() {
        for index in note.textBlocks.indices {
            if let view = textViews[note.textBlocks[index].id] {
                layoutTextView(view, at: index)
            }
        }
        for photo in note.photos {
            photoViews[photo.id]?.frame = photo.frame.scaled(by: Double(scale))
        }
    }

    /// Converts a point in the canvas (content coordinates) to page coordinates.
    private func pagePoint(_ point: CGPoint) -> CGPoint {
        let scale = self.scale
        return CGPoint(x: point.x / scale, y: point.y / scale)
    }

    private func refreshEmptiness() {
        let empty = canvasView.drawing.strokes.isEmpty
            && note.photos.isEmpty
            && note.textBlocks.allSatisfy { $0.isBlank }
        if empty != isEmpty {
            isEmpty = empty
        }
    }

    // MARK: - Saving

    private func markChanged() {
        hasUnsavedChanges = true
        refreshEmptiness()
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    // MARK: - Text

    @objc private func handleTextTap(_ recognizer: UITapGestureRecognizer) {
        guard tool == .text, recognizer.state == .ended else { return }
        let point = pagePoint(recognizer.location(in: canvasView))
        let block = TextBlock(frame: PageGeometry.newTextBlockFrame(at: point, pageWidth: note.pageWidth))
        note.textBlocks.append(block)
        let view = addTextView(for: block)
        updateContentSize()
        view.becomeFirstResponder()
    }

    @discardableResult
    private func addTextView(for block: TextBlock) -> TextBlockView {
        let view = TextBlockView(blockID: block.id)
        view.text = block.text
        view.delegate = self
        view.inputAccessoryView = makeKeyboardToolbar()
        canvasView.textLayer.addSubview(view)
        textViews[block.id] = view
        if let index = note.textBlocks.firstIndex(where: { $0.id == block.id }) {
            layoutTextView(view, at: index)
        }
        return view
    }

    /// Sizes a text view for the current scale and records its height in page points.
    private func layoutTextView(_ view: TextBlockView, at index: Int) {
        let scale = self.scale
        let block = note.textBlocks[index]
        view.font = UIFont.systemFont(ofSize: CGFloat(PageGeometry.fontSize) * scale)
        let width = CGFloat(block.frame.width) * scale
        let fitting = view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        let height = max(fitting.height, CGFloat(PageGeometry.lineHeight) * scale)
        view.frame = CGRect(
            x: CGFloat(block.frame.x) * scale,
            y: CGFloat(block.frame.y) * scale,
            width: width,
            height: height
        )
        note.textBlocks[index].frame.height = Double(height / scale)
    }

    /// A bar above the keyboard with a Done button, since the iPhone keyboard has no dismiss key.
    private func makeKeyboardToolbar() -> UIToolbar {
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        toolbar.items = [
            UIBarButtonItem(systemItem: .flexibleSpace),
            UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
                self?.canvasView.endEditing(true)
            })
        ]
        toolbar.sizeToFit()
        return toolbar
    }

    private func removeTextBlock(id: UUID) {
        textViews[id]?.removeFromSuperview()
        textViews[id] = nil
        note.textBlocks.removeAll { $0.id == id }
    }

    private func scrollCaretIntoView(_ view: UITextView) {
        guard let range = view.selectedTextRange else { return }
        let caret = view.caretRect(for: range.end)
        guard !caret.isNull, !caret.isInfinite else { return }
        let rect = view.convert(caret, to: canvasView).insetBy(dx: 0, dy: -32)
        canvasView.scrollRectToVisible(rect, animated: true)
    }

    @objc private func keyboardDidShow(_ notification: Notification) {
        if let active = textViews.values.first(where: { $0.isFirstResponder }) {
            scrollCaretIntoView(active)
        }
    }

    // MARK: - Photos

    @objc private func handlePhotoDrag(_ recognizer: UIPanGestureRecognizer) {
        guard tool == .photo else { return }
        let location = recognizer.location(in: canvasView)

        switch recognizer.state {
        case .began:
            cancelPhotoArea()
            let translation = recognizer.translation(in: canvasView)
            photoDragStart = CGPoint(x: location.x - translation.x, y: location.y - translation.y)
            updateSelection(to: location)
        case .changed:
            updateSelection(to: location)
        case .ended:
            guard let start = photoDragStart else { return }
            photoDragStart = nil
            let area = PageGeometry.photoFrame(
                from: pagePoint(start),
                to: pagePoint(location),
                pageWidth: note.pageWidth
            )
            if let area {
                pendingPhotoArea = area
                canvasView.showSelection(area.scaled(by: Double(scale)))
                presentPhotoSourceMenu(for: area)
            } else {
                canvasView.hideSelection()
            }
        default:
            photoDragStart = nil
            canvasView.hideSelection()
        }
    }

    private func updateSelection(to location: CGPoint) {
        guard let start = photoDragStart else { return }
        let rect = CGRect(
            x: min(start.x, location.x),
            y: min(start.y, location.y),
            width: abs(location.x - start.x),
            height: abs(location.y - start.y)
        )
        canvasView.showSelection(rect)
    }

    private func presentPhotoSourceMenu(for area: PageRect) {
        guard let presenter = canvasView.nearestViewController else {
            cancelPhotoArea()
            return
        }
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Photo Library", style: .default) { [weak self] _ in
            self?.presentLibrary(from: presenter)
        })
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            sheet.addAction(UIAlertAction(title: "Take Photo", style: .default) { [weak self] _ in
                self?.presentCamera(from: presenter)
            })
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in
            self?.cancelPhotoArea()
        })
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = canvasView
            popover.sourceRect = area.scaled(by: Double(scale))
        }
        presenter.present(sheet, animated: true)
    }

    private func presentLibrary(from presenter: UIViewController) {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        presenter.present(picker, animated: true)
    }

    private func presentCamera(from presenter: UIViewController) {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = self
        presenter.present(picker, animated: true)
    }

    private func cancelPhotoArea() {
        pendingPhotoArea = nil
        photoDragStart = nil
        canvasView.hideSelection()
    }

    private func placePhoto(_ image: UIImage) {
        guard let area = pendingPhotoArea else { return }
        cancelPhotoArea()
        guard let data = ImageProcessing.jpegData(for: image),
              let fileName = try? store.saveImage(data, noteID: note.id) else { return }

        let item = PhotoItem(frame: area, fileName: fileName)
        note.photos.append(item)
        addPhotoView(for: item, image: UIImage(data: data))
        updateContentSize()
        markChanged()
    }

    private func addPhotoView(for item: PhotoItem, image: UIImage?) {
        let view = UIImageView(image: image ?? store.image(named: item.fileName, noteID: note.id))
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.layer.cornerRadius = 4
        view.backgroundColor = UIColor(white: 0.94, alpha: 1)
        view.isUserInteractionEnabled = true
        view.addInteraction(UIContextMenuInteraction(delegate: self))
        view.frame = item.frame.scaled(by: Double(scale))
        canvasView.photoLayer.addSubview(view)
        photoViews[item.id] = view
    }

    private func deletePhoto(id: UUID) {
        photoViews[id]?.removeFromSuperview()
        photoViews[id] = nil
        note.photos.removeAll { $0.id == id }
        updateContentSize()
        markChanged()
    }
}

// MARK: - PencilKit

extension NotePageController: PKCanvasViewDelegate {
    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard !isLoadingDrawing else { return }
        drawingChanged = true
        updateContentSize()
        markChanged()
    }
}

extension NotePageController: PKToolPickerObserver {
    func toolPickerFramesObscuredDidChange(_ toolPicker: PKToolPicker) {
        // Keep the bottom of the page reachable above the iPhone tool picker.
        let obscured = toolPicker.frameObscured(in: canvasView)
        let bottom = obscured.isNull ? 0 : max(0, canvasView.bounds.maxY - obscured.minY)
        canvasView.contentInset.bottom = bottom
        canvasView.verticalScrollIndicatorInsets.bottom = bottom
    }
}

// MARK: - Text editing

extension NotePageController: UITextViewDelegate {
    func textViewDidChange(_ textView: UITextView) {
        guard let view = textView as? TextBlockView,
              let index = note.textBlocks.firstIndex(where: { $0.id == view.blockID }) else { return }
        note.textBlocks[index].text = view.text
        layoutTextView(view, at: index)
        updateContentSize()
        scrollCaretIntoView(view)
        markChanged()
    }

    func textViewDidEndEditing(_ textView: UITextView) {
        guard let view = textView as? TextBlockView else { return }
        if view.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            removeTextBlock(id: view.blockID)
            updateContentSize()
        }
        markChanged()
    }
}

// MARK: - Gestures

extension NotePageController: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer === textTap else { return true }
        // A tap inside an existing text block belongs to that block, not to a new one.
        if let touched = touch.view, touched.isDescendant(of: canvasView.textLayer), touched !== canvasView.textLayer {
            return false
        }
        return true
    }
}

extension NotePageController: UIContextMenuInteractionDelegate {
    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard tool != .pen,
              let view = interaction.view,
              let id = photoViews.first(where: { $0.value === view })?.key else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let delete = UIAction(title: "Delete Photo", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
                self?.deletePhoto(id: id)
            }
            return UIMenu(children: [delete])
        }
    }
}

// MARK: - Photo pickers

extension NotePageController: PHPickerViewControllerDelegate {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider, provider.canLoadObject(ofClass: UIImage.self) else {
            cancelPhotoArea()
            return
        }
        provider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
            let image = object as? UIImage
            DispatchQueue.main.async {
                guard let self else { return }
                if let image {
                    self.placePhoto(image)
                } else {
                    self.cancelPhotoArea()
                }
            }
        }
    }
}

extension NotePageController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    func imagePickerController(
        _ picker: UIImagePickerController,
        didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
        picker.dismiss(animated: true)
        if let image = info[.originalImage] as? UIImage {
            placePhoto(image)
        } else {
            cancelPhotoArea()
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
        cancelPhotoArea()
    }
}
