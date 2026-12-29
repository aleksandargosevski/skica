import Foundation

/// Hue in degrees, the rest 0…1; what the color picker's field and sliders show.
public struct HSBColor: Equatable, Sendable {
    public var hue: Double
    public var saturation: Double
    public var brightness: Double

    public init(hue: Double, saturation: Double, brightness: Double) {
        self.hue = hue
        self.saturation = saturation
        self.brightness = brightness
    }

    public init(_ color: Color) {
        let c = color.components
        let high = max(c.red, c.green, c.blue)
        let range = high - min(c.red, c.green, c.blue)
        self.init(hue: hueAngle(c.red, c.green, c.blue, high: high, range: range), saturation: high == 0 ? 0 : range / high, brightness: high)
    }

    public func color(alpha: UInt8 = 255) -> Color {
        let chroma = brightness * saturation
        return Color(hue: hue, chroma: chroma, offset: brightness - chroma, alpha: alpha)
    }
}

/// Hue in degrees, the rest 0…1, as in CSS `hsl()`.
public struct HSLColor: Equatable, Sendable {
    public var hue: Double
    public var saturation: Double
    public var lightness: Double

    public init(hue: Double, saturation: Double, lightness: Double) {
        self.hue = hue
        self.saturation = saturation
        self.lightness = lightness
    }

    public init(_ color: Color) {
        let c = color.components
        let high = max(c.red, c.green, c.blue)
        let low = min(c.red, c.green, c.blue)
        let range = high - low
        let lightness = (high + low) / 2
        let spread = 1 - abs(2 * lightness - 1)
        self.init(hue: hueAngle(c.red, c.green, c.blue, high: high, range: range), saturation: spread < 1e-9 ? 0 : range / spread, lightness: lightness)
    }

    public func color(alpha: UInt8 = 255) -> Color {
        let chroma = (1 - abs(2 * lightness - 1)) * saturation
        return Color(hue: hue, chroma: chroma, offset: lightness - chroma / 2, alpha: alpha)
    }
}

/// A perceptual color: equal lightness looks equally light in every hue, which keeps generated
/// schemes balanced. Lightness 0…1, chroma from 0 (gray) to about 0.3, hue in degrees.
public struct OKLCHColor: Equatable, Sendable {
    public var lightness: Double
    public var chroma: Double
    public var hue: Double

    public init(lightness: Double, chroma: Double, hue: Double) {
        self.lightness = lightness
        self.chroma = chroma
        self.hue = hue
    }

    public init(_ color: Color) {
        func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        let c = color.components
        let (r, g, b) = (linear(c.red), linear(c.green), linear(c.blue))
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let labA = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let labB = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        let angle = atan2(labB, labA) * 180 / .pi
        self.init(lightness: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, chroma: hypot(labA, labB), hue: angle < 0 ? angle + 360 : angle)
    }

    /// The closest sRGB color of this lightness and hue; too much chroma is reduced.
    public var color: Color {
        var chroma = chroma
        var channels = srgb(chroma: chroma)
        while chroma > 0.001, channels.contains(where: { $0 < -0.001 || $0 > 1.001 }) {
            chroma *= 0.95
            channels = srgb(chroma: chroma)
        }
        return Color(red: byte(channels[0]), green: byte(channels[1]), blue: byte(channels[2]))
    }

    private func srgb(chroma: Double) -> [Double] {
        let a = chroma * cos(hue * .pi / 180)
        let b = chroma * sin(hue * .pi / 180)
        let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
        return [
            4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
        ].map { $0 <= 0.0031308 ? $0 * 12.92 : 1.055 * pow($0, 1 / 2.4) - 0.055 }
    }
}

extension Color {
    /// WCAG contrast with another color, 1…21 (4.5 is readable body text).
    public func contrast(with other: Color) -> Double {
        let (lighter, darker) = (max(luminance, other.luminance), min(luminance, other.luminance))
        return (lighter + 0.05) / (darker + 0.05)
    }

    private var luminance: Double {
        func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        let c = components
        return 0.2126 * linear(c.red) + 0.7152 * linear(c.green) + 0.0722 * linear(c.blue)
    }

    fileprivate init(hue: Double, chroma: Double, offset: Double, alpha: UInt8) {
        let sector = (hue.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 60
        let second = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
        let (r, g, b): (Double, Double, Double) = switch Int(sector) {
        case 0: (chroma, second, 0)
        case 1: (second, chroma, 0)
        case 2: (0, chroma, second)
        case 3: (0, second, chroma)
        case 4: (second, 0, chroma)
        default: (chroma, 0, second)
        }
        self.init(red: byte(r + offset), green: byte(g + offset), blue: byte(b + offset), alpha: alpha)
    }
}

private func byte(_ value: Double) -> UInt8 {
    UInt8((min(max(value, 0), 1) * 255).rounded())
}

private func hueAngle(_ red: Double, _ green: Double, _ blue: Double, high: Double, range: Double) -> Double {
    guard range > 0 else { return 0 }
    let sector: Double = if high == red {
        (green - blue) / range
    } else if high == green {
        (blue - red) / range + 2
    } else {
        (red - green) / range + 4
    }
    return sector < 0 ? (sector + 6) * 60 : sector * 60
}
