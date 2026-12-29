import AppKit
import SkicaCore
import SwiftUI

/// Lets the color picker of a fill switch between a solid color and gradients.
struct FillEditing {
    let fill: Fill
    /// The undo name, a key that merges quick changes, and the change.
    let update: (String, String?, (inout Fill) -> Void) -> Void
}

/// The color popover: fill type, saturation and brightness, hue, opacity, values, and the colors of the
/// document. Dragging is one undo step.
struct ColorPicker: View {
    let color: SkicaCore.Color
    var fillEditing: FillEditing?
    let onChange: (SkicaCore.Color) -> Void

    @Environment(DocumentEditor.self) private var editor: DocumentEditor?
    @State private var hsb = HSBColor(hue: 0, saturation: 0, brightness: 0)
    @State private var selectedStop = 0
    @State private var documentColors: [SkicaCore.Color] = []

    private static let width: CGFloat = 248

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let fillEditing {
                FillTypeTabs(editing: fillEditing)
                if let gradient = fillEditing.fill.gradient {
                    GradientBar(gradient: gradient, selected: $selectedStop) { name, key, body in updateGradient(name, key, body) }
                }
            }
            SaturationField(hsb: hsb) { apply($0) }
                .frame(height: 150)
            HStack(spacing: 10) {
                IconButton(symbol: "eyedropper", help: "Pick a color from the screen", action: pickFromScreen)
                VStack(spacing: 8) {
                    SliderTrack(value: hsb.hue / 360, colors: stride(from: 0.0, through: 360, by: 60).map { HSBColor(hue: $0, saturation: 1, brightness: 1).color() },
                                label: "Hue") { apply(HSBColor(hue: $0 * 360, saturation: hsb.saturation, brightness: hsb.brightness)) }
                    SliderTrack(value: Double(current.alpha) / 255, colors: [current.withAlpha(0), current.withAlpha(255)], label: "Opacity") {
                        emit(current.withAlpha(UInt8(($0 * 255).rounded())))
                    }
                }
            }
            ColorValueFields(color: current, hsb: hsb, onChange: emit)
            if let editor { palette(editor) }
        }
        .padding(12)
        .frame(width: Self.width + 24)
        .onAppear {
            hsb = HSBColor(current)
            documentColors = editor?.document.unlinkedColors(limit: 20) ?? []
        }
        .onChange(of: current) { _, new in
            // The hue of grays and the saturation of black are not in the color; keep the ones chosen here.
            guard !hsb.color().hasSameRGB(as: new) else { return }
            var updated = HSBColor(new)
            if updated.saturation == 0 { updated.hue = hsb.hue }
            hsb = updated
        }
    }

    /// The edited color: the fill's, or that of the selected gradient stop.
    private var current: SkicaCore.Color {
        guard let stops = fillEditing?.fill.gradient?.stops else { return color }
        return (stops[safe: selectedStop] ?? stops.first)?.color ?? color
    }

    private func apply(_ new: HSBColor) {
        hsb = new
        emit(new.color(alpha: current.alpha))
    }

    private func emit(_ new: SkicaCore.Color) {
        if fillEditing?.fill.gradient != nil {
            updateGradient("Change Gradient", "stop-\(selectedStop)") { $0.stops[safe: min(selectedStop, $0.stops.count - 1)]?.color = new }
        } else {
            onChange(new)
        }
    }

    private func updateGradient(_ name: String, _ key: String?, _ body: (inout SkicaCore.Gradient) -> Void) {
        fillEditing?.update(name, key) { fill in
            guard var gradient = fill.gradient else { return }
            body(&gradient)
            fill.gradient = gradient
        }
    }

    private func pickFromScreen() {
        NSColorSampler().show { picked in
            guard let picked, let new = SkicaCore.Color(cgColor: picked.cgColor) else { return }
            emit(new.withAlpha(current.alpha))
        }
    }

    // MARK: Document colors

    @ViewBuilder
    private func palette(_ editor: DocumentEditor) -> some View {
        let _ = editor.revision
        let assets = editor.document.assets
        Divider()
        HStack {
            Text(assets.schemeName ?? "Palette").font(.system(size: 11, weight: .semibold))
            if let linked = editor.document.swatch(of: current) {
                Label(linked.name, systemImage: "link").font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            ColorSchemesButton()
        }
        ChipGrid {
            ForEach(assets.swatches) { swatch in
                ColorChip(color: swatch.color, isSelected: current.swatchID == swatch.id, help: swatch.name) {
                    var linked = swatch.linkedColor
                    if current.alpha > 0 { linked.alpha = current.alpha }
                    emit(linked)
                }
            }
            if editor.document.swatch(of: current) == nil {
                Button { addToPalette(editor) } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: ColorChip.size, height: ColorChip.size)
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1, dash: [2, 2])))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Add this color to the palette")
            }
        }
        if !documentColors.isEmpty {
            Text("In This Document").font(.system(size: 11, weight: .semibold))
            ChipGrid {
                ForEach(documentColors, id: \.self) { color in
                    ColorChip(color: color, isSelected: color == current, help: color.hex) { emit(color) }
                }
            }
        }
    }

    /// Adds the color and links it, as one step.
    private func addToPalette(_ editor: DocumentEditor) {
        editor.beginMergingEdits()
        defer { editor.endMergingEdits() }
        let plain = current.withAlpha(255)
        editor.addSwatch(plain)
        guard let swatch = editor.document.assets.swatches.first(where: { $0.color.hex == plain.hex }) else { return }
        var linked = swatch.linkedColor
        linked.alpha = current.alpha
        emit(linked)
    }
}

/// Opens the color schemes; also closes the popover it is in.
struct ColorSchemesButton: View {
    @Environment(\.performCommand) private var perform
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button {
            dismiss()
            perform(.colorSchemes)
        } label: {
            HStack(spacing: 5) {
                Text("Schemes…")
                Text((NSApp.delegate as? AppDelegate)?.keymap.primary(for: .colorSchemes)?.displayText ?? "").foregroundStyle(.tertiary)
            }
            .font(.system(size: 11))
        }
        .buttonStyle(.borderless)
        .help("Browse color schemes, or make one from a color")
    }
}

private struct PerformCommandKey: EnvironmentKey {
    static let defaultValue: (CommandID) -> Void = { _ in }
}

extension EnvironmentValues {
    /// Runs a command in the document's window.
    var performCommand: (CommandID) -> Void {
        get { self[PerformCommandKey.self] }
        set { self[PerformCommandKey.self] = newValue }
    }
}

// MARK: Fill type and gradient

private struct FillTypeTabs: View {
    let editing: FillEditing

    var body: some View {
        Picker("Fill type", selection: Binding(get: { editing.fill.gradient?.kind }, set: choose)) {
            Text("Solid").tag(SkicaCore.Gradient.Kind?.none)
            Text("Linear").tag(SkicaCore.Gradient.Kind?.some(.linear))
            Text("Radial").tag(SkicaCore.Gradient.Kind?.some(.radial))
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.small)
    }

    private func choose(_ kind: SkicaCore.Gradient.Kind?) {
        editing.update("Change Fill Type", nil) { fill in
            if let kind {
                fill.switchToGradient(kind)
            } else {
                if let first = fill.gradient?.stops.first { fill.color = first.color }
                fill.gradient = nil
            }
        }
    }
}

private extension Fill {
    /// Keeps existing stops when changing between gradient kinds; starts from the solid color otherwise.
    mutating func switchToGradient(_ kind: SkicaCore.Gradient.Kind) {
        let fresh = SkicaCore.Gradient.fading(color, kind: kind)
        guard var current = gradient else {
            gradient = fresh
            return
        }
        current.kind = kind
        current.from = fresh.from
        current.to = fresh.to
        gradient = current
    }
}

/// The gradient with its stops: click to add one, drag to move, − to remove; and its angle.
private struct GradientBar: View {
    let gradient: SkicaCore.Gradient
    @Binding var selected: Int
    let update: (String, String?, (inout SkicaCore.Gradient) -> Void) -> Void

    private static let knob: CGFloat = 14

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { proxy in
                let width = proxy.size.width - Self.knob
                ZStack(alignment: .leading) {
                    Checkerboard()
                        .overlay(LinearGradient(stops: gradient.swiftUIStops, startPoint: .leading, endPoint: .trailing))
                        .clipShape(Capsule())
                        .overlay(Capsule().strokeBorder(.primary.opacity(0.12)))
                        .frame(height: 12)
                    ForEach(Array(gradient.stops.enumerated()), id: \.offset) { index, stop in
                        ColorKnob(color: stop.color, size: Self.knob, isSelected: index == selected)
                            .offset(x: stop.position * width)
                    }
                }
                .frame(maxHeight: .infinity)
                .continuousDrag { location, isPress in
                    drag(to: (location.x - Self.knob / 2) / width, tolerance: Self.knob / 2 / width, isPress: isPress)
                }
            }
            .frame(height: 18)
            .help("Click to add a stop, drag to move it")
            HStack(spacing: 6) {
                NumberField(.symbol("arrow.left.and.right"), help: "Stop position", value: gradient.stops[safe: selected].map { ($0.position * 100).rounded() },
                            minimum: 0, maximum: 100, suffix: "%") { position in
                    update("Move Gradient Stop", "stop-position-\(selected)") { $0.stops[safe: selected]?.position = position / 100 }
                }
                if gradient.kind == .linear {
                    NumberField(.symbol("arrow.up.right"), help: "Angle", value: gradient.angle.rounded(), suffix: "°") { angle in
                        update("Change Gradient Angle", "gradient-angle") { $0.angle = angle }
                    }
                }
                IconButton(symbol: "minus", help: "Remove stop") {
                    let index = selected
                    update("Remove Gradient Stop", nil) { if $0.stops.count > 2, $0.stops.indices.contains(index) { $0.stops.remove(at: index) } }
                    selected = max(index - 1, 0)
                }
                .disabled(gradient.stops.count <= 2)
                .opacity(gradient.stops.count <= 2 ? 0.35 : 1)
            }
        }
        .onChange(of: gradient.stops.count, initial: true) { _, count in selected = min(selected, count - 1) }
    }

    private func drag(to location: Double, tolerance: Double, isPress: Bool) {
        let position = min(max(location, 0), 1)
        if isPress {
            let nearest = gradient.stops.indices.min { abs(gradient.stops[$0].position - location) < abs(gradient.stops[$1].position - location) }
            if let nearest, abs(gradient.stops[nearest].position - location) <= tolerance {
                selected = nearest
            } else {
                selected = gradient.stops.count
                update("Add Gradient Stop", nil) { $0.stops.append(GradientStop(position: position, color: $0.color(at: position))) }
            }
            return
        }
        update("Move Gradient Stop", nil) { $0.stops[safe: selected]?.position = position }
    }
}

extension SkicaCore.Gradient {
    var swiftUIStops: [SwiftUI.Gradient.Stop] {
        stops.sorted { $0.position < $1.position }.map { .init(color: SwiftUI.Color(cgColor: $0.color.cgColor), location: $0.position) }
    }
}

// MARK: Field and sliders

/// Saturation to the right, brightness up.
private struct SaturationField: View {
    let hsb: HSBColor
    let onChange: (HSBColor) -> Void

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                SwiftUI.Color(cgColor: HSBColor(hue: hsb.hue, saturation: 1, brightness: 1).color().cgColor)
                LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.primary.opacity(0.12)))
            .overlay {
                ColorKnob(color: hsb.color(), size: 16)
                    .position(x: hsb.saturation * size.width, y: (1 - hsb.brightness) * size.height)
            }
            .continuousDrag { location, _ in
                let across = Double(min(max(location.x / size.width, 0), 1))
                let down = Double(min(max(location.y / size.height, 0), 1))
                onChange(HSBColor(hue: hsb.hue, saturation: across, brightness: 1 - down))
            }
        }
        .accessibilityLabel("Saturation and brightness")
    }
}

private struct SliderTrack: View {
    let value: Double
    let colors: [SkicaCore.Color]
    let label: String
    let onChange: (Double) -> Void

    private static let knob: CGFloat = 14

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width - Self.knob
            ZStack(alignment: .leading) {
                Checkerboard()
                    .overlay(LinearGradient(colors: colors.map { SwiftUI.Color(cgColor: $0.cgColor) }, startPoint: .leading, endPoint: .trailing))
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(.primary.opacity(0.12)))
                    .frame(height: 10)
                ColorKnob(color: nil, size: Self.knob).offset(x: value * width)
            }
            .frame(maxHeight: .infinity)
            .continuousDrag { location, _ in
                let share: CGFloat = (location.x - Self.knob / 2) / width
                onChange(Double(min(max(share, 0), 1)))
            }
        }
        .frame(height: Self.knob)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((value * 100).rounded()))%")
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 0.05 : -0.05
            onChange(min(max(value + step, 0), 1))
        }
    }
}

private struct ColorKnob: View {
    let color: SkicaCore.Color?
    let size: CGFloat
    var isSelected = false

    var body: some View {
        Circle()
            .fill(color.map { SwiftUI.Color(cgColor: $0.withAlpha(255).cgColor) } ?? .clear)
            .overlay(Circle().strokeBorder(.white, lineWidth: isSelected ? 3 : 2))
            .overlay(Circle().stroke(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.black.opacity(0.25)), lineWidth: isSelected ? 1.5 : 0.5))
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
    }
}

private extension View {
    /// Reports the pointer from the press on (true for the press itself); everything until the
    /// release is one undo step.
    func continuousDrag(_ onChange: @escaping (CGPoint, Bool) -> Void) -> some View {
        modifier(ContinuousDrag(onChange: onChange))
    }
}

private struct ContinuousDrag: ViewModifier {
    let onChange: (CGPoint, Bool) -> Void

    @Environment(DocumentEditor.self) private var editor: DocumentEditor?

    func body(content: Content) -> some View {
        content.overlay {
            DragArea(onPress: { point in
                editor?.beginMergingEdits()
                onChange(point, true)
            }, onDrag: { onChange($0, false) }, onRelease: { editor?.endMergingEdits() })
        }
    }
}

private struct DragArea: NSViewRepresentable {
    let onPress: (CGPoint) -> Void
    let onDrag: (CGPoint) -> Void
    let onRelease: () -> Void

    func makeNSView(context: Context) -> DragView { DragView(area: self) }
    func updateNSView(_ view: DragView, context: Context) { view.area = self }

    final class DragView: NSView {
        var area: DragArea
        private var isDragging = false

        init(area: DragArea) {
            self.area = area
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override var isFlipped: Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            isDragging = true
            area.onPress(convert(event.locationInWindow, from: nil))
        }

        override func mouseDragged(with event: NSEvent) {
            area.onDrag(convert(event.locationInWindow, from: nil))
        }

        override func mouseUp(with event: NSEvent) {
            finish()
        }

        /// The popover can close mid-drag.
        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil { finish() }
        }

        private func finish() {
            guard isDragging else { return }
            isDragging = false
            area.onRelease()
        }
    }
}

// MARK: Values

/// The color as hex, RGB or HSL numbers, and its opacity.
private struct ColorValueFields: View {
    let color: SkicaCore.Color
    let hsb: HSBColor
    let onChange: (SkicaCore.Color) -> Void

    private enum Format: String, CaseIterable {
        case hex = "HEX", rgb = "RGB", hsl = "HSL"
    }

    @AppStorage("SkicaColorFormat") private var format = Format.hex

    var body: some View {
        HStack(spacing: 4) {
            MenuField(prefix: nil, title: format.rawValue, options: Format.allCases.map(\.rawValue)) { format = Format(rawValue: $0) ?? .hex }
                .frame(width: 62)
            switch format {
            case .hex:
                HexField(color: color, showsOpacity: false, commit: onChange)
            case .rgb:
                channel("Red", \.red)
                channel("Green", \.green)
                channel("Blue", \.blue)
            case .hsl:
                hslField("Hue", \.hue, scale: 1, maximum: 360)
                hslField("Saturation", \.saturation, scale: 100, maximum: 100)
                hslField("Lightness", \.lightness, scale: 100, maximum: 100)
            }
            NumberField(nil, help: "Opacity", value: (Double(color.alpha) / 255 * 100).rounded(), minimum: 0, maximum: 100, suffix: "%") {
                onChange(color.withAlpha(UInt8(($0 / 100 * 255).rounded())))
            }
            .frame(width: 48)
        }
    }

    private func channel(_ help: String, _ value: WritableKeyPath<SkicaCore.Color, UInt8>) -> some View {
        NumberField(nil, help: help, value: Double(color[keyPath: value]), minimum: 0, maximum: 255) { number in
            var new = color
            new.swatchID = nil
            new[keyPath: value] = UInt8(number.rounded())
            onChange(new)
        }
    }

    private func hslField(_ help: String, _ value: WritableKeyPath<HSLColor, Double>, scale: Double, maximum: Double) -> some View {
        var hsl = HSLColor(color)
        if hsl.saturation == 0 { hsl.hue = hsb.hue }
        return NumberField(nil, help: help, value: (hsl[keyPath: value] * scale).rounded(), minimum: 0, maximum: maximum) { number in
            var new = hsl
            new[keyPath: value] = number / scale
            onChange(new.color(alpha: color.alpha))
        }
    }
}

// MARK: Chips

private struct ChipGrid<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(ColorChip.size), spacing: 3), count: 10), alignment: .leading, spacing: 4) { content }
    }
}

private struct ColorChip: View {
    static let size: CGFloat = 22

    let color: SkicaCore.Color
    let isSelected: Bool
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Checkerboard()
                .overlay(SwiftUI.Color(cgColor: color.cgColor))
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.15)))
                .padding(isSelected ? 2.5 : 0)
                .overlay { if isSelected { RoundedRectangle(cornerRadius: 6).strokeBorder(.tint, lineWidth: 1.5) } }
                .frame(width: Self.size, height: Self.size)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}

extension SkicaCore.Color {
    func withAlpha(_ alpha: UInt8) -> SkicaCore.Color {
        var copy = self
        copy.alpha = alpha
        return copy
    }
}
