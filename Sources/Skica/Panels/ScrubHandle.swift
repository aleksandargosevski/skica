import AppKit
import SkicaCore
import SwiftUI

/// An invisible area that changes a number by dragging left or right (⇧ moves ten times as far).
/// It goes over a field's icon or label; the whole drag is one undo step.
struct ScrubHandle: View {
    /// The value a drag starts from; nil (mixed values) turns dragging off.
    let value: Double?
    let onChange: (Double) -> Void

    @Environment(DocumentEditor.self) private var editor: DocumentEditor?

    var body: some View {
        if let value {
            ScrubArea(value: value, onBegin: { editor?.beginMergingEdits() }, onChange: onChange, onEnd: { editor?.endMergingEdits() })
        }
    }
}

private struct ScrubArea: NSViewRepresentable {
    let value: Double
    let onBegin: () -> Void
    let onChange: (Double) -> Void
    let onEnd: () -> Void

    func makeNSView(context: Context) -> ScrubView { ScrubView(area: self) }
    func updateNSView(_ view: ScrubView, context: Context) { view.area = self }

    final class ScrubView: NSView {
        private static let pointsPerStep = 2.0

        var area: ScrubArea
        private var start: Double?
        private var steps = 0.0
        private var lastSent = 0.0

        init(area: ScrubArea) {
            self.area = area
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .resizeLeftRight)
        }

        override func mouseDown(with event: NSEvent) {
            start = area.value
            lastSent = area.value
            steps = 0
            area.onBegin()
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start else { return }
            steps += Double(event.deltaX) / Self.pointsPerStep * (event.modifierFlags.contains(.shift) ? 10 : 1)
            let value = start + steps.rounded()
            guard value != lastSent else { return }
            lastSent = value
            area.onChange(value)
        }

        override func mouseUp(with event: NSEvent) {
            finish()
        }

        /// The field can disappear mid-drag, e.g. when the selection changes from the keyboard.
        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil { finish() }
        }

        private func finish() {
            guard start != nil else { return }
            start = nil
            area.onEnd()
        }
    }
}
