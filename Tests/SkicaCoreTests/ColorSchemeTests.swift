import Foundation
import Testing
@testable import SkicaCore

@Suite struct ColorSchemeTests {
    private let samples = ["#000000", "#FFFFFF", "#808080", "#FF0000", "#00FF00", "#0000FF", "#5B5BD6", "#0E5FFF", "#FFC53D", "#123456"].compactMap { Color(hex: $0) }

    @Test func colorSpacesConvertBack() {
        for color in samples {
            #expect(HSBColor(color).color() == color)
            #expect(HSLColor(color).color() == color)
            #expect(OKLCHColor(color).color == color)
        }
    }

    @Test func builtInSchemesAreReadable() {
        #expect(ColorScheme.builtIn.count == 50)
        #expect(Set(ColorScheme.builtIn.map(\.id)).count == ColorScheme.builtIn.count)
        for scheme in ColorScheme.builtIn {
            #expect(scheme[.text].contrast(with: scheme[.background]) >= 4.5, "\(scheme.id) text")
            #expect(scheme[.muted].contrast(with: scheme[.background]) >= 3, "\(scheme.id) muted")
        }
    }

    @Test func generatedSchemesKeepTheColorAndStayReadable() {
        for color in samples {
            let schemes = ColorScheme.generated(from: color)
            #expect(schemes.count == 12)
            for scheme in schemes {
                #expect(scheme[.primary] == color)
                #expect(scheme[.text].contrast(with: scheme[.background]) >= 7, "\(color) \(scheme.id)")
                #expect(scheme[.muted].contrast(with: scheme[.surface]) >= 4.5, "\(color) \(scheme.id)")
            }
        }
    }
}

@Suite struct ColorLinkTests {
    let fixture = Fixture()
    let editor: DocumentEditor
    let undo = UndoManager()

    init() {
        undo.groupsByEvent = false
        editor = DocumentEditor(document: fixture.document)
        editor.undoManager = undo
        editor.applyScheme(ColorScheme.builtIn[0])
        editor.select([fixture.oval])
    }

    private func swatch(_ role: SchemeRole) throws -> Swatch {
        try #require(editor.document.assets.swatches.first { $0.role == role })
    }

    private var ovalColor: Color? { editor.document.layers[fixture.oval]?.style.fills.first?.color }

    @Test func switchingSchemesRecolorsLinkedLayers() throws {
        let primary = try swatch(.primary)
        editor.applyColor(primary.linkedColor)
        editor.applyScheme(ColorScheme.builtIn[1])
        #expect(editor.document.assets.swatches.count == SchemeRole.allCases.count)
        #expect(try swatch(.primary).id == primary.id)
        #expect(ovalColor?.hex == ColorScheme.builtIn[1][.primary].hex)
        undo.undo()
        #expect(ovalColor?.hex == ColorScheme.builtIn[0][.primary].hex)
        #expect(editor.document.assets.schemeName == ColorScheme.builtIn[0].name)
    }

    @Test func editingASwatchKeepsOpacitySetByHand() throws {
        let primary = try swatch(.primary)
        var faded = primary.linkedColor
        faded.alpha = 128
        editor.applyColor(faded)
        editor.updateSwatch(primary.id) { $0.color = Color(hex: "#112233")! }
        #expect(ovalColor?.hex == "#11223380")
    }

    @Test func gradientsShadowsTextStylesAndOverridesFollow() throws {
        let primary = try swatch(.primary)
        let linked = primary.linkedColor
        var instance = SymbolInstance(symbolID: .make())
        instance.overrides = [fixture.oval: LayerOverride(color: linked)]
        let text = Layer(name: "Text", kind: .text(TextContent("Hi", style: TextStyle(color: linked))), frame: Rect(x: 0, y: 0, width: 50, height: 20))
        let symbol = Layer(name: "Instance", kind: .symbolInstance(instance), frame: Rect(x: 0, y: 0, width: 50, height: 20))
        editor.perform("Set Up") { transaction in
            transaction.update(fixture.oval) { layer in
                layer.style = Style(fills: [Fill(.white, gradient: Gradient(stops: [GradientStop(position: 0, color: linked)]))],
                                    borders: [Border(linked)], shadows: [Shadow(color: linked)], innerShadows: [Shadow(color: linked)])
            }
            transaction.createSharedStyle(from: fixture.oval, name: "Style")
            transaction.insert(text, into: .page(editor.pageID))
            transaction.insert(symbol, into: .page(editor.pageID))
        }
        let new = Color(hex: "#112233")!
        editor.updateSwatch(primary.id) { $0.color = new }

        let style = try #require(editor.document.layers[fixture.oval]?.style)
        #expect(style.fills[0].gradient?.stops[0].color.hex == new.hex)
        #expect([style.borders[0].color, style.shadows[0].color, style.innerShadows[0].color].allSatisfy { $0.hex == new.hex })
        #expect(!editor.document.isOutOfSync(fixture.oval))
        #expect(editor.document.layers[text.id]?.textContent?.leadingStyle.color.hex == new.hex)
        #expect(editor.document.layers[symbol.id]?.symbolInstance?.overrides[fixture.oval]?.color?.hex == new.hex)
    }

    @Test func linksAreSavedAndDeletedSwatchesLetGo() throws {
        editor.applyColor(try swatch(.accent).linkedColor)
        let reopened = try DocumentArchive.decode(DocumentArchive.encode(editor.document))
        #expect(reopened == editor.document)

        editor.removeScheme()
        #expect(editor.document.assets.swatches.isEmpty)
        #expect(ovalColor == ColorScheme.builtIn[0][.accent])
    }

    @Test func pastingUsesTheOtherDocumentsPalette() throws {
        editor.applyColor(try swatch(.primary).linkedColor)
        let clipboard = LayerClipboard(copying: [fixture.oval], from: editor.document)

        let other = DocumentEditor(document: Document())
        other.paste(clipboard)
        #expect(other.selectedLayers.first?.style.fills.first?.color == ColorScheme.builtIn[0][.primary])

        editor.applyScheme(ColorScheme.builtIn[1])
        editor.paste(clipboard)
        #expect(editor.selectedLayers.first?.style.fills.first?.color == (try swatch(.primary).linkedColor))
    }

    @Test func linksMatchingColors() throws {
        editor.applyColor(ColorScheme.builtIn[0][.primary])
        editor.linkMatchingColors()
        #expect(ovalColor == (try swatch(.primary).linkedColor))
    }

    @Test func commandLineColorsAreLinked() throws {
        try editor.run(commandLine: "fill $accent")
        #expect(ovalColor == (try swatch(.accent).linkedColor))
    }
}
