import Foundation

/// Colors linked to palette swatches. A linked color stores its own value too, so drawing and
/// exporting need no lookup; changing the swatch rewrites the value everywhere it is used.
extension Swatch {
    /// The swatch's color, linked to it.
    public var linkedColor: Color {
        var linked = color
        linked.swatchID = id
        return linked
    }

    /// `linked` after the swatch changed from `old`; an opacity set by hand is kept.
    func updating(_ linked: Color, from old: Color) -> Color {
        var updated = linkedColor
        if linked.alpha != old.alpha { updated.alpha = linked.alpha }
        return updated
    }
}

extension Document {
    /// The palette swatch a color is linked to, if it still exists.
    public func swatch(of color: Color) -> Swatch? {
        color.swatchID.flatMap { id in assets.swatches.first { $0.id == id } }
    }

    /// Whether any layer has a color that follows the palette.
    public var hasLinkedColors: Bool {
        var found = false
        for var layer in layers.values where !found {
            layer.mapColors { color in
                if swatch(of: color) != nil { found = true }
                return color
            }
        }
        return found
    }

    /// Colors used in the document that are not linked to the palette, most used first.
    public func unlinkedColors(limit: Int) -> [Color] {
        var counts: [Color: Int] = [:]
        for var layer in layers.values {
            layer.mapColors { color in
                if swatch(of: color) == nil {
                    var plain = color
                    plain.swatchID = nil
                    counts[plain, default: 0] += 1
                }
                return color
            }
        }
        return counts.sorted { ($0.value, $1.key.hex) > ($1.value, $0.key.hex) }.prefix(limit).map(\.key)
    }
}

extension Transaction {
    /// Colors of the document's scheme take the scheme's values (or are added), and everything
    /// linked to them follows.
    public mutating func applyScheme(_ scheme: ColorScheme) {
        var changed: [(old: Swatch, new: Swatch)] = []
        updateAssets { assets in
            let previous = Dictionary(assets.swatches.compactMap { swatch in swatch.role.map { ($0, swatch) } }, uniquingKeysWith: { first, _ in first })
            let swatches = SchemeRole.allCases.map { role in
                guard let old = previous[role] else { return Swatch(name: role.title, color: scheme[role], role: role) }
                var new = old
                new.color = scheme[role]
                changed.append((old, new))
                return new
            }
            assets.swatches = swatches + assets.swatches.filter { $0.role == nil }
            assets.schemeName = scheme.name
        }
        recolor(changed)
    }

    /// Removes the scheme's colors; layers keep how they look.
    public mutating func removeScheme() {
        for swatch in document.assets.swatches where swatch.role != nil { deleteSwatch(swatch.id) }
        updateAssets { $0.schemeName = nil }
    }

    /// Links colors that look exactly like a palette color to it.
    public mutating func linkMatchingColors() {
        let palette = document.assets.swatches
        mapAllColors { color in
            guard color.swatchID == nil, let match = palette.first(where: { $0.color.hasSameRGB(as: color) }) else { return color }
            var linked = color
            linked.swatchID = match.id
            return linked
        }
    }

    /// Updates links in layers that came from another document: known swatches give their color,
    /// others are dropped.
    mutating func refreshColorLinks(in ids: some Sequence<LayerID>) {
        let swatches = Dictionary(document.assets.swatches.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for id in ids {
            mapColors(of: id) { color in
                guard let link = color.swatchID else { return color }
                var updated = color
                if let swatch = swatches[link] {
                    updated = swatch.linkedColor
                    updated.alpha = color.alpha
                } else {
                    updated.swatchID = nil
                }
                return updated
            }
        }
    }

    mutating func recolor(_ changed: [(old: Swatch, new: Swatch)]) {
        let changes = Dictionary(changed.filter { $0.old.color != $0.new.color }.map { ($0.old.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard !changes.isEmpty else { return }
        mapAllColors { color in
            guard let id = color.swatchID, let change = changes[id] else { return color }
            return change.new.updating(color, from: change.old.color)
        }
    }

    mutating func unlinkColors(from id: SwatchID) {
        mapAllColors { color in
            guard color.swatchID == id else { return color }
            var plain = color
            plain.swatchID = nil
            return plain
        }
    }

    private mutating func mapAllColors(_ change: (Color) -> Color) {
        for id in Array(document.layers.keys) { mapColors(of: id, change) }
        updateAssets { assets in
            for index in assets.sharedStyles.indices { assets.sharedStyles[index].content.mapColors(change) }
        }
    }

    private mutating func mapColors(of id: LayerID, _ change: (Color) -> Color) {
        guard let layer = document.layers[id] else { return }
        var mapped = layer
        mapped.mapColors(change)
        if mapped != layer { update(id) { $0 = mapped } }
    }
}

extension Color {
    public func hasSameRGB(as other: Color) -> Bool {
        red == other.red && green == other.green && blue == other.blue
    }
}

private extension Layer {
    /// Passes every color of the layer through `change`.
    mutating func mapColors(_ change: (Color) -> Color) {
        style.mapColors(change)
        if var content = textContent {
            for index in content.runs.indices { content.runs[index].style.color = change(content.runs[index].style.color) }
            kind = .text(content)
        }
        if var instance = symbolInstance {
            for id in instance.overrides.keys {
                if let color = instance.overrides[id]?.color { instance.overrides[id]?.color = change(color) }
            }
            kind = .symbolInstance(instance)
        }
    }
}

private extension Style {
    mutating func mapColors(_ change: (Color) -> Color) {
        for index in fills.indices {
            fills[index].color = change(fills[index].color)
            for stop in fills[index].gradient?.stops.indices ?? 0..<0 {
                if let color = fills[index].gradient?.stops[stop].color { fills[index].gradient?.stops[stop].color = change(color) }
            }
        }
        for index in borders.indices { borders[index].color = change(borders[index].color) }
        for index in shadows.indices { shadows[index].color = change(shadows[index].color) }
        for index in innerShadows.indices { innerShadows[index].color = change(innerShadows[index].color) }
    }
}

private extension SharedStyle.Content {
    mutating func mapColors(_ change: (Color) -> Color) {
        switch self {
        case .layer(var style):
            style.mapColors(change)
            self = .layer(style)
        case .text(var style, let alignment):
            style.color = change(style.color)
            self = .text(style, alignment: alignment)
        }
    }
}
