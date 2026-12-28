import AppKit
import CoreText
import SkicaCore
import SwiftUI

/// The font palette, and Google Fonts downloaded when something needs them.
extension DocumentWindowController {
    /// Lists every installed font family, then the rest of Google Fonts, which download when
    /// chosen. The new font keeps the closest weight.
    func showFontPalette() {
        guard editor.selectedLayers.contains(where: { $0.textContent != nil }) else { return NSSound.beep() }
        let installed = NSFontManager.shared.availableFontFamilies.map { family in
            PaletteItem(id: "font-\(family)", title: family, symbol: "textformat", run: { [weak self] in self?.applyFont(family) })
        }
        let missing = Set(GoogleFonts.missing(among: GoogleFonts.families.map(\.name)).map(\.name))
        let downloadable = GoogleFonts.families.filter { missing.contains($0.name) }.map { family in
            PaletteItem(id: "google-\(family.name)", title: family.name, subtitle: "Google Fonts · \(family.category)",
                        symbol: "arrow.down.circle", run: { [weak self] in self?.downloadAndApply(family) })
        }
        let palette = PaletteView(placeholder: "Font family, installed or from Google Fonts…", items: installed + downloadable, search: { _ in [] }) { [weak self] in
            self?.closeOverlay()
        }
        showOverlay(AnyView(palette), alignment: .top)
    }

    private func downloadAndApply(_ family: GoogleFonts.Family) {
        let selection = editor.selection
        installFonts([family], failed: { [weak self] error in self?.presentError(error) }) { [weak self] in
            // Another selection by now should not change its font.
            guard let self, self.editor.selection == selection else { return }
            self.applyFont(family.name)
        }
    }

    private func applyFont(_ family: String) {
        applyTextStyle("Change Font") { style in
            let current = TextFontInfo(TextLayout.font(for: style))
            var style = style
            if let face = FontFaces.face(family: family, weight: current.weight, italic: current.isItalic) { style.fontName = face }
            return style
        }
    }

    /// Installs `families` (right away when there are none), then calls `completion`. Without
    /// `failed`, failures are shown in the status line and `completion` still runs.
    func installFonts(_ families: [GoogleFonts.Family], failed: ((Error) -> Void)? = nil, completion: @escaping () -> Void) {
        guard !families.isEmpty else { return completion() }
        let names = families.map(\.name).formatted(.list(type: .and).locale(Locale(identifier: "en")))
        let progress = "Downloading \(names)…"
        state.message = progress
        Task { @MainActor [weak self] in
            let failures = await GoogleFonts.install(families)
            if self?.state.message == progress { self?.state.message = nil }
            if let failed, let failure = failures.first { return failed(failure.error) }
            if failures.isEmpty { self?.showMessage("Installed \(names)") } else { self?.showFontFailures(failures) }
            completion()
        }
    }

    func showFontFailures(_ failures: [(family: GoogleFonts.Family, error: Error)]) {
        guard !failures.isEmpty else { return }
        showMessage(failures.map(\.error.localizedDescription).joined(separator: " "))
    }

    /// Once per window: offers to download Google Fonts the document uses that are not installed.
    func offerMissingFonts() {
        guard !hasCheckedFonts, let window else { return }
        hasCheckedFonts = true
        let families = GoogleFonts.missing(among: editor.document.missingGoogleFaces().values.map(\.name))
        guard !families.isEmpty else {
            editor.relinkMissingFaces()
            return
        }
        let alert = NSAlert()
        alert.messageText = families.count == 1 ? "This document uses a font that is not installed." : "This document uses \(families.count) fonts that are not installed."
        alert.informativeText = "Google Fonts has \(families.map(\.name).formatted(.list(type: .and).locale(Locale(identifier: "en")))). Until installed, the text is shown in another font."
        alert.addButton(withTitle: "Download")
        alert.addButton(withTitle: "Not Now")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            self?.installFonts(families) { [weak self] in self?.editor.relinkMissingFaces() }
        }
    }
}
