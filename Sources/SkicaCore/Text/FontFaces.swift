import CoreText
import Foundation

/// Finds installed font faces by family name and CSS-style weight (100–900) with Core Text.
public enum FontFaces {
    /// The PostScript name of the face of `family` closest to `weight` and `italic`, or nil
    /// when no such family is installed.
    public static func face(family: String, weight: Int?, italic: Bool = false) -> String? {
        guard let familyName = installedFamily(matching: family) else { return nil }
        let query = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: familyName] as CFDictionary)
        let descriptors = CTFontDescriptorCreateMatchingFontDescriptors(query, nil) as? [CTFontDescriptor] ?? []
        // Slant matters most, then a normal width over condensed or expanded, then the weight.
        let ranked = descriptors.map { descriptor -> (rank: (Int, Double, Int), name: String) in
            let info = TextFontInfo(CTFontCreateWithFontDescriptor(descriptor, 12, nil))
            let traits = CTFontDescriptorCopyAttribute(descriptor, kCTFontTraitsAttribute) as? NSDictionary
            let width = (traits?[kCTFontWidthTrait] as? NSNumber)?.doubleValue ?? 0
            return ((info.isItalic == italic ? 0 : 1, abs(width), abs(info.weight - (weight ?? 400))), info.postScriptName)
        }
        return ranked.min { $0.rank < $1.rank }?.name
    }

    /// The installed family name matching `name` regardless of case and spaces.
    public static func installedFamily(matching name: String) -> String? {
        let wanted = normalize(name)
        return installedFamilies().first { normalize($0) == wanted }
    }

    /// The installed face to use for a PostScript name that is not installed itself, e.g.
    /// `OpenSansRoman-Bold` for `OpenSans-Bold` when Open Sans is there as a variable font.
    static func substitute(for postScriptName: String, family: String) -> String? {
        let style = postScriptName.drop { $0 != "-" }.lowercased()
        let weights = [("thin", 100), ("extralight", 200), ("ultralight", 200), ("light", 300), ("medium", 500), ("semibold", 600),
                       ("demibold", 600), ("extrabold", 800), ("ultrabold", 800), ("bold", 700), ("black", 900), ("heavy", 900)]
        let weight = weights.first { style.contains($0.0) }?.1
        return face(family: family, weight: weight, italic: style.contains("italic") || style.contains("oblique"))
    }

    static func installedFamilyKeys() -> Set<String> {
        Set(installedFamilies().map(normalize))
    }

    static func normalize(_ name: String) -> String {
        name.lowercased().filter { !$0.isWhitespace && $0 != "-" }
    }

    private static func installedFamilies() -> [String] {
        CTFontManagerCopyAvailableFontFamilyNames() as? [String] ?? []
    }
}

/// What SVG and CSS need to name a font face: family, weight (100–900) and slant.
public struct TextFontInfo: Equatable, Sendable {
    public var family: String
    public var weight: Int
    public var isItalic: Bool
    public var postScriptName: String

    public init(_ font: CTFont) {
        family = CTFontCopyFamilyName(font) as String
        postScriptName = CTFontCopyPostScriptName(font) as String
        weight = Self.cssWeight(of: font)
        isItalic = CTFontGetSymbolicTraits(font).contains(.traitItalic)
    }

    /// The weight the font file declares, rounded to hundreds. Core Text's own -1…1 weights are
    /// ambiguous: -0.4 is Light in some fonts and ExtraLight in others.
    private static func cssWeight(of font: CTFont) -> Int {
        let weightAxis = 0x7767_6874 // 'wght'
        let variation = CTFontCopyVariation(font) as? [Int: Double]
        let declared = variation?[weightAxis] ?? os2Weight(of: font) ?? 400
        return min(max(Int((declared / 100).rounded()) * 100, 100), 900)
    }

    private static func os2Weight(of font: CTFont) -> Double? {
        guard let table = CTFontCopyTable(font, CTFontTableTag(kCTFontTableOS2), []) as Data?, table.count >= 6 else { return nil }
        let weight = Int(table[table.startIndex + 4]) << 8 | Int(table[table.startIndex + 5])
        return weight > 0 ? Double(weight) : nil
    }
}
