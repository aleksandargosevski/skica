import AppKit
import SkicaCore
import SwiftUI

/// Shown when two or more layers are selected: boolean operations, grouping and masking.
struct CombineSection: View {
    let layers: [Layer]
    let perform: (CommandID) -> Void

    private static let rows: [[CommandID]] = [
        [.booleanUnion, .booleanSubtract, .booleanIntersect],
        [.booleanDifference, .group, .toggleMask],
    ]

    var body: some View {
        let canCombine = layers.filter(\.canBeCombined).count >= 2 && Set(layers.map(\.parent)).count == 1
        InspectorSection {
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(Self.rows, id: \.self) { row in
                    GridRow {
                        ForEach(row, id: \.self) { command in
                            CombineButton(command: command) { perform(command) }
                                .disabled(command.booleanOperation != nil && !canCombine)
                        }
                    }
                }
            }
        }
    }
}

private struct CombineButton: View {
    let command: CommandID
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        let shortcut = (NSApp.delegate as? AppDelegate)?.keymap.primary(for: command)?.displayText ?? ""
        Button(action: action) {
            HStack(spacing: 6) {
                icon.frame(width: 16, height: 16)
                VStack(alignment: .leading, spacing: 0) {
                    Text(command.title).font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                    Text(shortcut).font(.system(size: 9)).foregroundStyle(.tertiary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(height: 34)
            .background(SwiftUI.Color.primary.opacity(isHovered && isEnabled ? 0.1 : 0.055), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.4)
        .onHover { isHovered = $0 }
        .help("\(command.title) (\(shortcut))")
        .accessibilityLabel(command.title)
    }

    @ViewBuilder
    private var icon: some View {
        if let operation = command.booleanOperation {
            BooleanIcon(operation: operation)
        } else {
            Image(systemName: command.symbolName).font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }
}

/// Two overlapping squares with the area the operation keeps filled in.
private struct BooleanIcon: View {
    let operation: BooleanOperation

    var body: some View {
        let bottom = Path(CGRect(x: 1, y: 1, width: 9, height: 9))
        let top = Path(CGRect(x: 6, y: 6, width: 9, height: 9))
        ZStack {
            result(bottom, top).fill(.tint.opacity(0.75), style: FillStyle(eoFill: true))
            bottom.stroke(.secondary, lineWidth: 1)
            top.stroke(.secondary, lineWidth: 1)
        }
    }

    private func result(_ bottom: Path, _ top: Path) -> Path {
        switch operation {
        case .union: bottom.union(top)
        case .subtract: bottom.subtracting(top)
        case .intersect: bottom.intersection(top)
        case .difference: bottom.symmetricDifference(top)
        }
    }
}

private extension CommandID {
    var booleanOperation: BooleanOperation? {
        switch self {
        case .booleanUnion: .union
        case .booleanSubtract: .subtract
        case .booleanIntersect: .intersect
        case .booleanDifference: .difference
        default: nil
        }
    }
}
