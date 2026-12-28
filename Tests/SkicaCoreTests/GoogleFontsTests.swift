import CoreText
import Foundation
import Testing
@testable import SkicaCore

@Suite struct GoogleFontsTests {
    @Test func findsFamiliesByNameAndFace() {
        #expect(GoogleFonts.families.count > 1500)
        #expect(GoogleFonts.family(named: "open sans")?.name == "Open Sans")
        #expect(GoogleFonts.family(ofFace: "OpenSans-Bold")?.name == "Open Sans")
        #expect(GoogleFonts.family(ofFace: "OpenSansRoman-SemiBold")?.name == "Open Sans")
        #expect(GoogleFonts.family(ofFace: "Inter18pt-Regular")?.name == "Inter")
        #expect(GoogleFonts.family(ofFace: "HelveticaNeue-Bold") == nil)
    }

    @Test func takesVariableFontsAndOnlyTrustedFontFiles() throws {
        let manifest = """
        )]}'
        {"manifest": {"files": [], "fileRefs": [
          {"filename": "Inter-VariableFont_wght.ttf", "url": "https://fonts.gstatic.com/a.ttf"},
          {"filename": "static/Inter_18pt-Bold.ttf", "url": "https://fonts.gstatic.com/b.ttf"},
          {"filename": "../../evil.ttf", "url": "https://fonts.gstatic.com/c.ttf"},
          {"filename": "Other.ttf", "url": "https://example.com/d.ttf"},
          {"filename": "run.sh", "url": "https://fonts.gstatic.com/e.sh"}]}}
        """
        #expect(try GoogleFonts.files(inManifest: Data(manifest.utf8)).map(\.name) == ["Inter-VariableFont_wght.ttf", "evil.ttf"])
    }

    @Test func picksTheFaceByItsDeclaredWeight() {
        #expect(FontFaces.face(family: "Helvetica Neue", weight: 300) == "HelveticaNeue-Light")
        #expect(FontFaces.face(family: "Helvetica Neue", weight: 100) == "HelveticaNeue-UltraLight")
        #expect(FontFaces.face(family: "Helvetica Neue", weight: 700, italic: true) == "HelveticaNeue-BoldItalic")
        #expect(FontFaces.face(family: "Helvetica Neue", weight: nil) == "HelveticaNeue")
        #expect(FontFaces.substitute(for: "Whatever-LightItalic", family: "Helvetica Neue") == "HelveticaNeue-LightItalic")
    }

    @Test func readsFontFamiliesOfSVG() {
        let svg = """
        <svg><style>.a { font-family: "Open Sans", sans-serif; }</style><text font-family="Manrope">A</text>
        <text style="font-family:&quot;DM Sans&quot;;font-size:12px">B</text><text font-family="'Fira Code', monospace">C</text></svg>
        """
        #expect(SVGImporter.fontFamilies(in: Data(svg.utf8)) == ["Open Sans", "Manrope", "DM Sans", "Fira Code"])
    }
}
