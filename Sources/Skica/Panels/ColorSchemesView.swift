import SkicaCore
import SwiftUI

/// Built-in color schemes, and schemes made from any color typed or picked. The selected one shows
/// on the canvas right away; ↩ keeps it, esc puts the document back.
struct ColorSchemesView: View {
    let editor: DocumentEditor
    /// The selection's color, offered as a start for making schemes.
    let selectionColor: SkicaCore.Color?
    let close: () -> Void

    @State private var query = ""
    @State private var selectedID: String?
    @State private var hasLinkedColors = true

    var body: some View {
        let schemes = self.schemes
        VStack(spacing: 0) {
            header(schemes)
            Divider()
            if schemes.isEmpty {
                Text("No matches. Type a color like #0E5FFF to make schemes from it.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list(schemes)
            }
            Divider()
            if !hasLinkedColors {
                Text("No layer uses palette colors yet, so nothing changes on the canvas. Pick the scheme's colors in the color picker, and layers follow the scheme from then on.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
            }
            footer
        }
        .frame(width: 380, height: 620)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.25), radius: 24, y: 10)
        .onChange(of: query) { selectedID = nil }
        .onAppear { hasLinkedColors = editor.document.hasLinkedColors }
    }

    private func header(_ schemes: [SkicaCore.ColorScheme]) -> some View {
        HStack(spacing: 8) {
            KeyTextField(
                text: $query,
                placeholder: "Search, or type a color: #0E5FFF",
                font: .systemFont(ofSize: 14),
                isBordered: false,
                focusOnAppear: true,
                onSubmit: use,
                onStep: { direction, _ in
                    move(by: -direction, in: schemes)
                    return true
                }
            )
            .frame(height: 26)
            if let selectionColor, baseColor == nil {
                Button("From Selection") { query = String(selectionColor.hex.prefix(7)) }
                    .controlSize(.small)
                    .help("Make schemes from the selected layer's color")
            }
            ColorSwatch(color: baseColor ?? selectionColor ?? SkicaCore.Color(hex: "#5B5BD6")!) { query = String($0.hex.prefix(7)) }
                .help("Make schemes from a color")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func list(_ schemes: [SkicaCore.ColorScheme]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(schemes) { scheme in
                        Button { preview(scheme) } label: {
                            SchemeRow(scheme: scheme, isSelected: scheme.id == selectedID)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(6)
            }
            .onChange(of: selectedID) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text("↑↓ try").foregroundStyle(.secondary)
            Spacer()
            Button("Cancel  esc", action: close)
            Button("Use Scheme  ↩", action: use)
                .disabled(selectedID == nil)
        }
        .font(.system(size: 11))
        .controlSize(.small)
        .padding(.horizontal, 14)
        .frame(height: 40)
    }

    private var baseColor: SkicaCore.Color? {
        SkicaCore.Color(hex: query)
    }

    private var schemes: [SkicaCore.ColorScheme] {
        if let baseColor { return SkicaCore.ColorScheme.generated(from: baseColor) }
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return SkicaCore.ColorScheme.builtIn }
        return SkicaCore.ColorScheme.builtIn
            .compactMap { scheme in FuzzyMatch.score(trimmed, in: "\(scheme.name) \(scheme.detail)").map { (scheme, $0) } }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }

    private func move(by offset: Int, in schemes: [SkicaCore.ColorScheme]) {
        guard !schemes.isEmpty else { return }
        let current = schemes.firstIndex { $0.id == selectedID }
        let next = current.map { ($0 + offset + schemes.count) % schemes.count } ?? (offset > 0 ? 0 : schemes.count - 1)
        preview(schemes[next])
    }

    private func preview(_ scheme: SkicaCore.ColorScheme) {
        selectedID = scheme.id
        if !editor.isLiveEditing { editor.beginLiveEdit() }
        editor.updateLiveEdit { $0.applyScheme(scheme) }
    }

    private func use() {
        guard selectedID != nil else { return NSSound.beep() }
        editor.endLiveEdit("Color Scheme")
        close()
    }
}

private struct SchemeRow: View {
    let scheme: SkicaCore.ColorScheme
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(scheme.name).font(.system(size: 12, weight: .medium))
                Text(scheme.detail).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            SchemeStrip(colors: SchemeRole.allCases.map { scheme[$0] })
                .frame(height: 26)
        }
        .padding(8)
        .background(isSelected ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 8))
        .overlay { if isSelected { RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, lineWidth: 1.5) } }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A scheme's colors side by side.
struct SchemeStrip: View {
    let colors: [SkicaCore.Color]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(colors.enumerated()), id: \.offset) { _, color in
                SwiftUI.Color(cgColor: color.cgColor)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.12)))
    }
}
