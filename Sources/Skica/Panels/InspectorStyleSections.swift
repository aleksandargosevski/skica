import AppKit
import SkicaCore
import SwiftUI

/// Fills, borders and shadows share the list UI: a colored row each, with show/hide and remove.
protocol PaintItem: Equatable {
    var isEnabled: Bool { get set }
    var color: SkicaCore.Color { get set }
}

extension Fill: PaintItem {}
extension Border: PaintItem {}
extension Shadow: PaintItem {}

/// A list section of the style (fills, borders, shadows, inner shadows). Edits apply to every
/// selected layer that has an item at that index; the list shown is the first layer's.
struct PaintListSection<Item: PaintItem, Extra: View>: View {
    let title: String
    let editor: DocumentEditor
    let layers: [Layer]
    let items: WritableKeyPath<Style, [Item]>
    let makeItem: () -> Item
    var fillEditing: (Int, Item) -> FillEditing? = { _, _ in nil }
    /// An optional button in each row.
    var accessory: (Int, Item) -> AnyView? = { _, _ in nil }
    /// Fields shown on the color's line instead of its hex code.
    var fields: (Int, Item) -> AnyView? = { _, _ in nil }
    @ViewBuilder let extra: (Int, Item) -> Extra

    var body: some View {
        let list = layers.first?.style[keyPath: items] ?? []
        InspectorSection(title: title, onAdd: { editor.updateSelection("Add \(title)") { $0.style[keyPath: items].append(makeItem()) } }) {
            ForEach(Array(list.enumerated()), id: \.offset) { index, item in
                PaintRow(
                    color: item.color,
                    isEnabled: item.isEnabled,
                    swatch: swatch(for: item),
                    caption: (item as? Fill)?.gradient.map { $0.kind == .linear ? "Linear" : "Radial" },
                    fields: fields(index, item),
                    fillEditing: fillEditing(index, item),
                    accessory: accessory(index, item),
                    onColor: { color, live in update(index, "Change \(title)", key: live ? "\(title)-\(index)" : nil) { $0.color = color } },
                    onToggle: { update(index, item.isEnabled ? "Hide \(title)" : "Show \(title)") { $0.isEnabled.toggle() } },
                    onRemove: {
                        editor.updateSelection("Remove \(title)") { layer in
                            if layer.style[keyPath: items].indices.contains(index) { layer.style[keyPath: items].remove(at: index) }
                        }
                    }
                ) {
                    extra(index, item)
                }
            }
        }
    }

    /// Changes the item at `index` on every selected layer that has one.
    func update(_ index: Int, _ actionName: String, key: String? = nil, _ body: (inout Item) -> Void) {
        editor.updateSelection(actionName, coalescingKey: key) { layer in
            guard layer.style[keyPath: items].indices.contains(index) else { return }
            body(&layer.style[keyPath: items][index])
        }
    }

    private func swatch(for item: Item) -> AnyShapeStyle? {
        guard let fill = item as? Fill, let gradient = fill.gradient else { return nil }
        let stops = gradient.swiftUIStops
        return gradient.kind == .linear
            ? AnyShapeStyle(LinearGradient(stops: stops, startPoint: gradient.from.swiftUI, endPoint: gradient.to.swiftUI))
            : AnyShapeStyle(RadialGradient(stops: stops, center: gradient.from.swiftUI, startRadius: 0, endRadius: 13))
    }
}

/// Solid colors and gradients; the color picker switches between them and edits gradient stops.
struct FillsSection: View {
    let editor: DocumentEditor
    let layers: [Layer]

    var body: some View {
        PaintListSection(
            title: "Fill", editor: editor, layers: layers, items: \.fills, makeItem: { Fill(Tool.defaultFill) },
            fillEditing: { index, fill in
                FillEditing(fill: fill) { actionName, key, body in
                    editor.updateSelection(actionName, coalescingKey: key.map { "fill-\(index)-\($0)" }) { layer in
                        if layer.style.fills.indices.contains(index) { body(&layer.style.fills[index]) }
                    }
                }
            }
        ) { _, _ in EmptyView() }
    }
}

/// Color, position and width on one line; dashes, line ends and corners behind the ⋯ button.
struct BordersSection: View {
    let editor: DocumentEditor
    let layers: [Layer]

    @State private var expanded: Set<Int> = []

    var body: some View {
        let isLine = layers.allSatisfy { ShapePath.isOpen($0.kind) }
        PaintListSection(
            title: "Border", editor: editor, layers: layers, items: \.borders, makeItem: { Border(Tool.defaultBorder) },
            accessory: { index, _ in
                AnyView(IconButton(symbol: "ellipsis", help: "Dashes, line ends and corners") { expanded.formSymmetricDifference([index]) }
                    .background(expanded.contains(index) ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 5)))
            },
            fields: { index, border in AnyView(fields(index, border, isLine: isLine)) }
        ) { index, border in
            if expanded.contains(index) { details(index, border) }
        }
    }

    private func fields(_ index: Int, _ border: Border, isLine: Bool) -> some View {
        HStack(alignment: .top, spacing: 6) {
            LabeledField(label: "Hex") {
                HexField(color: border.color, showsOpacity: false) { color in update(index, "Change Border") { $0.color = color } }
            }
            if !isLine {
                LabeledField(label: border.position.rawValue.capitalized) {
                    Button {
                        OptionsMenu.show(Border.Position.allCases.map { $0.rawValue.capitalized }, selected: border.position.rawValue.capitalized) { choice in
                            update(index, "Change Border Position") { $0.position = Border.Position(rawValue: choice.lowercased()) ?? .center }
                        }
                    } label: {
                        FieldBox(prefix: nil, isFocused: false) {
                            BorderPositionIcon(position: border.position).frame(maxWidth: .infinity)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Border position: \(border.position.rawValue.capitalized)")
                }
                .frame(width: 42)
            }
            NumberField(nil, help: "Border width", value: border.width, minimum: 0, label: "Width") { width in
                update(index, "Change Border Width", "border-width-\(index)") { $0.width = width }
            }
            .frame(width: 42)
        }
    }

    private func details(_ index: Int, _ border: Border) -> some View {
        HStack(spacing: 6) {
            DashField(dashes: border.dashes) { dashes in update(index, "Change Dashes") { $0.dashes = dashes } }
            IconMenuButton(symbol: "line.diagonal", help: "Line ends", selected: border.cap.rawValue.capitalized,
                           options: Border.Cap.allCases.map { $0.rawValue.capitalized }) { choice in
                update(index, "Change Line Ends") { $0.cap = Border.Cap(rawValue: choice.lowercased()) ?? .butt }
            }
            IconMenuButton(symbol: "skew", help: "Corners", selected: border.join.rawValue.capitalized,
                           options: Border.Join.allCases.map { $0.rawValue.capitalized }) { choice in
                update(index, "Change Corners") { $0.join = Border.Join(rawValue: choice.lowercased()) ?? .miter }
            }
        }
    }

    private func update(_ index: Int, _ actionName: String, _ key: String? = nil, _ body: (inout Border) -> Void) {
        editor.updateSelection(actionName, coalescingKey: key) { layer in
            if layer.style.borders.indices.contains(index) { body(&layer.style.borders[index]) }
        }
    }
}

/// A shape's edge (thin) and where the border (thick) lies on it.
private struct BorderPositionIcon: View {
    let position: Border.Position

    var body: some View {
        let inset: CGFloat = switch position {
        case .center: 3
        case .inside: 4.5
        case .outside: 1.5
        }
        ZStack {
            Rectangle().inset(by: inset).stroke(.tint.opacity(0.55), lineWidth: 3)
            Rectangle().inset(by: 3).stroke(.primary, lineWidth: 1)
        }
        .frame(width: 16, height: 16)
    }
}

/// Color, offsets, blur and spread on one line; the hex code and opacity are in the color picker.
struct ShadowsSection: View {
    let title: String
    let editor: DocumentEditor
    let layers: [Layer]
    let items: WritableKeyPath<Style, [Shadow]>

    var body: some View {
        PaintListSection(
            title: title, editor: editor, layers: layers, items: items, makeItem: { Shadow() },
            fields: { index, shadow in
                AnyView(HStack(alignment: .top, spacing: 4) {
                    field("X", "Horizontal offset", index, shadow, \.x)
                    field("Y", "Vertical offset", index, shadow, \.y)
                    field("Blur", "Blur", index, shadow, \.blur, minimum: 0)
                    field("Spread", "Spread", index, shadow, \.spread)
                })
            }
        ) { _, _ in EmptyView() }
    }

    private func field(_ label: String, _ help: String, _ index: Int, _ shadow: Shadow, _ value: WritableKeyPath<Shadow, Double>, minimum: Double? = nil) -> some View {
        NumberField(nil, help: help, value: shadow[keyPath: value], minimum: minimum, label: label) { newValue in
            editor.updateSelection("Change \(title)", coalescingKey: "\(title)-\(label)-\(index)") { layer in
                if layer.style[keyPath: items].indices.contains(index) { layer.style[keyPath: items][index][keyPath: value] = newValue }
            }
        }
    }
}

/// Layer blur and blend mode.
struct EffectsSection: View {
    let editor: DocumentEditor
    let layers: [Layer]

    var body: some View {
        let blur = layers.first?.style.blur
        let blendModes = Set(layers.map(\.style.blendMode))
        InspectorSection(title: "Effects", onAdd: blur == nil ? { editor.updateSelection("Add Blur") { $0.style.blur = Blur() } } : nil) {
            MenuField(prefix: .symbol("square.on.square.intersection.dashed"),
                      title: blendModes.count == 1 ? blendModes.first!.title : "Mixed",
                      options: BlendMode.allCases.map(\.title)) { choice in
                let mode = BlendMode.allCases.first { $0.title == choice } ?? .normal
                editor.updateSelection("Change Blend Mode") { $0.style.blendMode = mode }
            }
            if let blur {
                HStack(spacing: 6) {
                    NumberField(.symbol("drop.halffull"), help: "Blur radius", value: blur.radius, minimum: 0) { radius in
                        editor.updateSelection("Change Blur", coalescingKey: "blur") { $0.style.blur?.radius = radius }
                    }
                    .opacity(blur.isEnabled ? 1 : 0.45)
                    IconButton(symbol: blur.isEnabled ? "eye" : "eye.slash", help: blur.isEnabled ? "Hide blur" : "Show blur") {
                        editor.updateSelection(blur.isEnabled ? "Hide Blur" : "Show Blur") { $0.style.blur?.isEnabled.toggle() }
                    }
                    IconButton(symbol: "minus", help: "Remove blur") {
                        editor.updateSelection("Remove Blur") { $0.style.blur = nil }
                    }
                }
            }
        }
    }
}

/// A choice from a short list, styled like the other inspector fields.
struct MenuField: View {
    let prefix: FieldPrefix?
    let title: String
    let options: [String]
    let choose: (String) -> Void

    /// SwiftUI's `Menu` flattens custom labels on macOS, so this is a button that pops up an NSMenu.
    var body: some View {
        Button {
            OptionsMenu.show(options, selected: title, choose: choose)
        } label: {
            FieldBox(prefix: prefix, isFocused: false) {
                Text(title)
                    .font(.system(size: 11))
                    .lineLimit(1)
                Spacer(minLength: 2)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A small icon button that opens a menu of choices; the help text names the current one.
struct IconMenuButton: View {
    let symbol: String
    let help: String
    let selected: String
    let options: [String]
    let choose: (String) -> Void

    var body: some View {
        IconButton(symbol: symbol, help: "\(help): \(selected)") {
            OptionsMenu.show(options, selected: selected, choose: choose)
        }
    }
}

/// A pop-up menu of strings at the pointer, with the current choice checked.
final class OptionsMenu: NSObject {
    private let choose: (String) -> Void

    private init(choose: @escaping (String) -> Void) {
        self.choose = choose
    }

    static func show(_ options: [String], selected: String, choose: @escaping (String) -> Void) {
        let handler = OptionsMenu(choose: choose)
        let menu = NSMenu()
        for option in options {
            let item = NSMenuItem(title: option, action: #selector(picked(_:)), keyEquivalent: "")
            item.target = handler
            item.state = option == selected ? .on : .off
            menu.addItem(item)
        }
        // The menu runs modally here, which keeps the handler alive until a choice is made.
        withExtendedLifetime(handler) {
            _ = menu.popUp(positioning: menu.items.first { $0.state == .on }, at: NSEvent.mouseLocation, in: nil)
        }
    }

    @objc private func picked(_ item: NSMenuItem) {
        choose(item.title)
    }
}

/// Dash and gap lengths typed as numbers, e.g. `4 2`; empty for a solid line.
private struct DashField: View {
    let dashes: [Double]
    let commit: ([Double]) -> Void

    @State private var text = ""
    @State private var isFocused = false

    var body: some View {
        FieldBox(prefix: .symbol("line.horizontal.3"), isFocused: isFocused) {
            KeyTextField(
                text: $text,
                placeholder: "Solid",
                font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular),
                isBordered: false,
                onSubmit: submit,
                onEndEditing: { text = Self.display(dashes) },
                onTab: submit,
                onFocusChange: { isFocused = $0 }
            )
        }
        .help("Dashes: dash and gap lengths, e.g. 4 2")
        .onAppear { text = Self.display(dashes) }
        .onChange(of: dashes) { text = Self.display(dashes) }
    }

    private static func display(_ dashes: [Double]) -> String {
        dashes.map(NumberField.display).joined(separator: " ")
    }

    private func submit() {
        let parts = text.split(whereSeparator: { $0 == " " || $0 == "," })
        let values = parts.compactMap { Double($0) }
        guard values.count == parts.count, values.allSatisfy({ $0 >= 0 }) else {
            NSSound.beep()
            text = Self.display(dashes)
            return
        }
        commit(values)
    }
}

extension SkicaCore.UnitPoint {
    var swiftUI: SwiftUI.UnitPoint { SwiftUI.UnitPoint(x: x, y: y) }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        get { indices.contains(index) ? self[index] : nil }
        set {
            guard let newValue, indices.contains(index) else { return }
            self[index] = newValue
        }
    }
}
