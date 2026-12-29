import Foundation

/// What a scheme's color is for. Every scheme has all roles, so switching schemes recolors
/// everything linked to them.
public enum SchemeRole: String, Codable, CaseIterable, Sendable {
    case primary, secondary, accent, background, surface, border, text, muted

    public var title: String { rawValue.capitalized }
}

/// A named set of colors that go together, one per role.
public struct ColorScheme: Equatable, Sendable, Identifiable {
    public var name: String
    /// Shown next to the name and searchable, e.g. "Dark".
    public var detail: String
    private let colors: [Color]

    public var id: String { name + detail }

    /// `colors` are in the order of `SchemeRole.allCases`.
    init(name: String, detail: String, colors: [Color]) {
        precondition(colors.count == SchemeRole.allCases.count, "A scheme needs one color per role")
        self.name = name
        self.detail = detail
        self.colors = colors
    }

    public subscript(role: SchemeRole) -> Color {
        colors[SchemeRole.allCases.firstIndex(of: role)!]
    }
}

// MARK: Generated schemes

extension ColorScheme {
    /// Light and dark schemes around `base`, which stays exactly as it is as the primary color.
    public static func generated(from base: Color) -> [ColorScheme] {
        var primary = base
        primary.alpha = 255
        primary.swatchID = nil
        return Harmony.allCases.flatMap { harmony in
            [generated(primary, harmony, isDark: false), generated(primary, harmony, isDark: true)]
        }
    }

    private enum Harmony: String, CaseIterable {
        case analogous = "Analogous"
        case complementary = "Complementary"
        case split = "Split Complementary"
        case triadic = "Triadic"
        case square = "Square"
        case monochromatic = "Monochromatic"

        /// Degrees around the color wheel from the primary to the secondary and accent colors.
        var hueShifts: (secondary: Double, accent: Double) {
            switch self {
            case .analogous: (30, -35)
            case .complementary: (20, 180)
            case .split: (150, 210)
            case .triadic: (120, 240)
            case .square: (90, 180)
            case .monochromatic: (0, 0)
            }
        }
    }

    private static func generated(_ primary: Color, _ harmony: Harmony, isDark: Bool) -> ColorScheme {
        let base = OKLCHColor(primary)
        let hue = base.hue
        let shifts = harmony.hueShifts
        let secondary: OKLCHColor
        let accent: OKLCHColor
        if harmony == .monochromatic {
            let step = base.lightness > 0.6 ? -0.16 : 0.16
            secondary = OKLCHColor(lightness: base.lightness + step, chroma: base.chroma * 0.8, hue: hue)
            accent = OKLCHColor(lightness: base.lightness + step * 1.8, chroma: base.chroma * 0.6, hue: hue)
        } else {
            // Grays and very light or dark colors still get lively companions.
            let chroma = max(base.chroma, 0.11)
            let lightness = min(max(base.lightness, 0.55), 0.78)
            secondary = OKLCHColor(lightness: lightness, chroma: chroma, hue: hue + shifts.secondary)
            accent = OKLCHColor(lightness: min(lightness + 0.06, 0.8), chroma: chroma, hue: hue + shifts.accent)
        }
        let tint = min(base.chroma, 0.1)
        func neutral(_ lightness: Double, _ strength: Double) -> Color {
            OKLCHColor(lightness: lightness, chroma: tint * strength, hue: hue).color
        }
        let neutrals = isDark
            ? [neutral(0.18, 0.15), neutral(0.23, 0.18), neutral(0.34, 0.2), neutral(0.96, 0.06), neutral(0.72, 0.15)]
            : [neutral(0.99, 0.04), neutral(0.965, 0.08), neutral(0.9, 0.12), neutral(0.23, 0.25), neutral(0.52, 0.2)]
        return ColorScheme(name: harmony.rawValue, detail: isDark ? "Dark" : "Light", colors: [primary, secondary.color, accent.color] + neutrals)
    }
}

// MARK: Built-in schemes

extension ColorScheme {
    /// Name, kind, then the colors in the order of `SchemeRole.allCases`.
    private static let table = """
    Indigo|Light|5B5BD6 8E4EC6 E54666 FFFFFF F7F7FA E6E6EC 1C1C28 6B6B7B
    Ocean|Light|0E6BA8 12A5B8 FF7F50 FBFDFE EFF6FA D5E4EC 0A2435 557082
    Forest|Light|2F6B4F 7BA05B E0A030 FBFCF9 F0F4EC D9E2D2 1B2A20 5C6F62
    Sunset|Light|E4572E F3A712 A23B72 FFFCF8 FDF1E6 F2DCC8 33191A 84605A
    Coral Reef|Light|FF6B6B 2EC4B6 FFBF46 FFFFFF FFF4F2 F6DDD9 2B2D42 6D6F85
    Lavender|Light|7C5CBF B794D6 F29CA3 FDFCFF F4F0FB E2DAF0 2A2140 6F658A
    Mint|Light|10A37F 5CC8A8 FF8A5B FBFEFD ECF8F4 CFE8E0 10312A 4F736A
    Citrus|Light|F08A00 A4C400 E5383B FFFEFA FFF7E3 F2E3B8 2E2508 776A3E
    Cherry|Light|C9184A FF758F 3A7CA5 FFFBFC FFF0F3 F7D3DB 34101C 85596A
    Slate|Light|334155 64748B 0EA5E9 FFFFFF F8FAFC E2E8F0 0F172A 64748B
    Sand|Light|A47148 D4A373 5F7A61 FEFCF8 F7F0E4 E7DAC5 33261A 7A6753
    Terracotta|Light|B5533C DDA15E 606C38 FEFAF4 F8EDE0 EAD6C2 2F1D17 7C6156
    Nordic|Light|3D5A80 98C1D9 EE6C4D FCFDFE EEF4F8 D4E1EA 1B2838 5B6E80
    Berry|Light|8F2D56 D81159 FFBC42 FFFCFD FBF0F4 EED5DF 2E0F1D 7D5768
    Sky|Light|0090FF 5EB1EF FFB224 FFFFFF F1F8FF D3E6F8 0B2540 587089
    Meadow|Light|4C9F38 A7C957 F2B705 FCFEFA F1F8EA D9E8CC 1C2B14 5E7252
    Peach|Light|F4845F F7B267 7A9E9F FFFDFB FFF3EC F8DDD0 3A211A 866A60
    Porcelain|Light|2A4D9B 6D8FD4 C8553D FFFFFF F5F7FB DCE3F0 14213D 5E6A85
    Olive|Light|6B705C A5A58D CB997E FDFCF8 F4F1E8 E1DCCB 2B2D22 6E7061
    Rose Quartz|Light|D66D8F 92A8D1 F7A072 FFFDFD FDF2F5 F2DBE2 38202A 876875
    Teal|Light|0F766E 14B8A6 F59E0B FFFFFF F0FAF8 CCE8E4 0C2B29 51716E
    Coffee|Light|6F4E37 A67B5B C9A227 FDFBF8 F5EEE7 E3D5C8 2A1C13 76604F
    Bauhaus|Light|D62828 1D4E89 F7B801 FFFDF7 F6F1E3 DED6C0 1A1A1A 66625A
    Swiss|Light|E30613 1A1A1A 0055A4 FFFFFF F5F5F5 DDDDDD 111111 666666
    Miami|Light|FF3E8A 00C2D1 FFC93C FFFDFE FFF0F6 F8D3E2 2A1330 7D5F80
    Monochrome|Light|18181B 52525B A1A1AA FFFFFF F4F4F5 E4E4E7 09090B 71717A
    Catppuccin Latte|Light|1E66F5 8839EF FE640B EFF1F5 E6E9EF BCC0CC 4C4F69 6C6F85
    Solarized|Light|268BD2 2AA198 CB4B16 FDF6E3 EEE8D5 D9D2BC 073642 657B83
    Gruvbox|Light|076678 79740E AF3A03 FBF1C7 F2E5BC D5C4A1 3C3836 7C6F64
    Rosé Pine Dawn|Light|286983 907AA9 D7827E FAF4ED FFFAF3 DFDAD9 464261 797593
    Midnight|Dark|7C83FF 4CC9F0 F72585 0D1021 161A30 2A3050 EEF0FF 9AA1C4
    Obsidian|Dark|8B8BFF 3DD6C6 FF8A65 111114 1B1B20 303038 F4F4F6 9D9DA8
    Deep Sea|Dark|22B8CF 4DABF7 FFA94D 071A24 0E2733 1D4152 E6F6FA 8DB0BD
    Evergreen|Dark|40C08A 9BD770 FFD166 0C1713 14231D 264036 E9F5EF 93B0A3
    Ember|Dark|FF6B35 F7C548 EF476F 17100E 231916 40302A FBEFEA B89E95
    Neon|Dark|00F5A0 00D9F5 FF2E93 0A0A12 14141F 2A2A3C F2F2FF 9494B0
    Plum|Dark|C77DFF 7B9BFF FF8FAB 160F1E 21182C 3B2D4D F6EEFC AD9CBE
    Graphite|Dark|60A5FA A3A3A3 FBBF24 171717 212121 383838 F5F5F5 A3A3A3
    Aurora|Dark|5EEAD4 A78BFA F9A8D4 0B1220 131C2E 26344D E8F0FC 94A5C2
    Crimson|Dark|F43F5E FB923C 38BDF8 160B0F 221318 40252D FCEBEF BD98A2
    Catppuccin Mocha|Dark|89B4FA CBA6F7 FAB387 1E1E2E 313244 45475A CDD6F4 A6ADC8
    Catppuccin Macchiato|Dark|8AADF4 C6A0F6 F5A97F 24273A 363A4F 494D64 CAD3F5 A5ADCB
    Catppuccin Frappé|Dark|8CAAEE CA9EE6 EF9F76 303446 414559 51576D C6D0F5 A5ADCE
    Nord|Dark|88C0D0 81A1C1 EBCB8B 2E3440 3B4252 4C566A ECEFF4 AEB8CA
    Dracula|Dark|BD93F9 8BE9FD FF79C6 282A36 343746 44475A F8F8F2 A3AED0
    Tokyo Night|Dark|7AA2F7 BB9AF7 FF9E64 1A1B26 24283B 3B4261 C0CAF5 9AA5CE
    Gruvbox|Dark|83A598 B8BB26 FE8019 282828 3C3836 504945 EBDBB2 A89984
    Solarized|Dark|268BD2 2AA198 CB4B16 002B36 073642 1F4B57 EEE8D5 93A1A1
    Rosé Pine|Dark|C4A7E7 9CCFD8 EBBCBA 191724 26233A 403D52 E0DEF4 908CAA
    One Dark|Dark|61AFEF C678DD E5C07B 282C34 31353F 4B5263 DCDFE4 9DA5B4
    """

    public static let builtIn: [ColorScheme] = table.split(separator: "\n").map { line in
        let parts = line.split(separator: "|").map(String.init)
        return ColorScheme(name: parts[0], detail: parts[1], colors: parts[2].split(separator: " ").compactMap { Color(hex: String($0)) })
    }
}
