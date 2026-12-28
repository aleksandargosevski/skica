import CoreText
import Foundation

extension Document {
    /// Google Fonts faces the document uses that this Mac cannot show, with their families.
    public func missingGoogleFaces() -> [String: GoogleFonts.Family] {
        var missing: [String: GoogleFonts.Family] = [:]
        for face in fontNames {
            let shown = CTFontCreateWithName(face as CFString, 12, nil)
            guard CTFontCopyPostScriptName(shown) as String != face, let family = GoogleFonts.family(ofFace: face),
                  FontFaces.normalize(CTFontCopyFamilyName(shown) as String) != FontFaces.normalize(family.name) else { continue }
            missing[face] = family
        }
        return missing
    }

    private var fontNames: Set<String> {
        var names = Set(layers.values.compactMap(\.textContent).flatMap { $0.runs.map(\.style.fontName) })
        for shared in assets.sharedStyles {
            if case .text(let style, _) = shared.content { names.insert(style.fontName) }
        }
        return names
    }
}

extension DocumentEditor {
    /// Switches faces whose family is installed under other face names to the matching face,
    /// e.g. `OpenSans-Bold` to `OpenSansRoman-Bold`. Returns whether anything changed.
    @discardableResult
    public func relinkMissingFaces() -> Bool {
        let replacements = document.missingGoogleFaces().reduce(into: [String: String]()) { result, missing in
            result[missing.key] = FontFaces.substitute(for: missing.key, family: missing.value.name)
        }
        guard !replacements.isEmpty else { return false }
        return perform("Replace Fonts") { transaction in
            for (id, layer) in document.layers {
                guard var content = layer.textContent, content.runs.contains(where: { replacements[$0.style.fontName] != nil }) else { continue }
                content.updateStyles { $0.fontName = replacements[$0.fontName] ?? $0.fontName }
                transaction.update(id) { $0.kind = .text(content) }
            }
            transaction.updateAssets { assets in
                for index in assets.sharedStyles.indices {
                    guard case .text(var style, let alignment) = assets.sharedStyles[index].content, let face = replacements[style.fontName] else { continue }
                    style.fontName = face
                    assets.sharedStyles[index].content = .text(style, alignment: alignment)
                }
            }
        }
    }

    /// Google Fonts families a command line asks for (`font Manrope 16 600`) that are not installed.
    public func missingGoogleFamilies(inCommandLine text: String) throws -> [GoogleFonts.Family] {
        GoogleFonts.missing(among: try LineCommandParser.parse(text, assets: document.assets).compactMap { command in
            if case .font(let family?, _, _) = command { family } else { nil }
        })
    }
}
