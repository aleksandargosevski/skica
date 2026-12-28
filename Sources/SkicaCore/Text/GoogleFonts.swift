import CoreText
import Foundation

/// Finds families in the Google Fonts catalog and installs them into `~/Library/Fonts`, where
/// macOS makes them available to Skica, its Quick Look extensions and every other app.
public enum GoogleFonts {
    public struct Family: Equatable, Sendable {
        public let name: String
        /// "Sans Serif", "Monospace"…
        public let category: String
    }

    /// Every family, most popular first.
    public static let families: [Family] = googleFontCatalog.split(separator: "\n").map { line in
        let parts = line.split(separator: "|").map(String.init)
        return Family(name: parts[0], category: parts[1])
    }

    private static let familiesByKey = Dictionary(families.map { (FontFaces.normalize($0.name), $0) }) { first, _ in first }

    public static func family(named name: String) -> Family? {
        familiesByKey[FontFaces.normalize(name)]
    }

    /// The family a PostScript name belongs to: `OpenSans-Bold` and `OpenSansRoman-Bold` (as macOS
    /// names the faces of some variable fonts) are both "Open Sans".
    public static func family(ofFace postScriptName: String) -> Family? {
        let base = String(postScriptName.prefix { $0 != "-" })
        return family(named: base) ?? family(named: base.replacing(#/(Roman|Italic|\d+pt)$/#, with: ""))
    }

    /// The catalog's families among `names` that are not installed.
    public static func missing(among names: some Sequence<String>) -> [Family] {
        let wanted = Set(names.map(FontFaces.normalize))
        guard !wanted.isEmpty else { return [] }
        let installed = FontFaces.installedFamilyKeys()
        return wanted.subtracting(installed).compactMap { familiesByKey[$0] }.sorted { $0.name < $1.name }
    }

    /// Downloads a family and returns once its faces can be used.
    public static func install(_ family: Family, session: URLSession = .shared) async throws {
        var fonts: [(name: String, data: Data)] = []
        for file in try await files(of: family, session: session) {
            let data = try await download(file.url, family: family, session: session)
            guard CTFontManagerCreateFontDescriptorFromData(data as CFData) != nil else {
                throw GoogleFontsError.unusable(family.name)
            }
            fonts.append((file.name, data))
        }
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Fonts", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for font in fonts { try font.data.write(to: folder.appendingPathComponent(font.name), options: .atomic) }
        try await waitUntilInstalled(family)
    }

    /// Installs several families at once; returns the ones that failed.
    public static func install(_ families: [Family], session: URLSession = .shared) async -> [(family: Family, error: Error)] {
        await withTaskGroup(of: (Family, Error)?.self) { group in
            for family in families {
                group.addTask {
                    do {
                        try await install(family, session: session)
                        return nil
                    } catch {
                        return (family, error)
                    }
                }
            }
            var failures: [(family: Family, error: Error)] = []
            for await case let failure? in group { failures.append(failure) }
            return failures
        }
    }

    struct File: Equatable {
        let name: String
        let url: URL
    }

    private static func files(of family: Family, session: URLSession) async throws -> [File] {
        var components = URLComponents(string: "https://fonts.google.com/download/list")!
        components.queryItems = [URLQueryItem(name: "family", value: family.name)]
        let files = try files(inManifest: await download(components.url!, family: family, session: session))
        guard !files.isEmpty else { throw GoogleFontsError.unusable(family.name) }
        return files
    }

    /// The font files to install from a download manifest. Families with a variable font also list
    /// static copies in `static/`; those are skipped, as some have other family names ("Inter 18pt").
    static func files(inManifest data: Data) throws -> [File] {
        struct Response: Decodable {
            struct Manifest: Decodable { let fileRefs: [Reference] }
            struct Reference: Decodable { let filename: String; let url: URL }
            let manifest: Manifest
        }
        // The JSON follows a line with )]}' that keeps browsers from running it as a script.
        let json = data.drop { $0 != UInt8(ascii: "{") }
        let references = try JSONDecoder().decode(Response.self, from: Data(json)).manifest.fileRefs.filter {
            ["ttf", "otf"].contains(($0.filename as NSString).pathExtension.lowercased())
                && $0.url.scheme == "https" && $0.url.host == "fonts.gstatic.com"
        }
        let main = references.filter { !$0.filename.hasPrefix("static/") }
        return (main.isEmpty ? references : main).map { File(name: ($0.filename as NSString).lastPathComponent, url: $0.url) }
    }

    private static func download(_ url: URL, family: Family, session: URLSession) async throws -> Data {
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(from: url)
        } catch {
            throw GoogleFontsError.unreachable(family.name, reason: error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw GoogleFontsError.unreachable(family.name, reason: "Google Fonts answered with status \(status).") }
        return data
    }

    /// macOS notices new files in the fonts folder after about a second.
    private static func waitUntilInstalled(_ family: Family) async throws {
        for _ in 0..<100 {
            if FontFaces.installedFamily(matching: family.name) != nil { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw GoogleFontsError.notActivated(family.name)
    }
}

public enum GoogleFontsError: LocalizedError, Equatable {
    case unreachable(String, reason: String)
    case unusable(String)
    case notActivated(String)

    public var errorDescription: String? {
        switch self {
        case .unreachable(let family, let reason): "Could not download \(family): \(reason)"
        case .unusable(let family): "Google Fonts has no usable files for \(family)."
        case .notActivated(let family): "\(family) was downloaded to ~/Library/Fonts, but macOS did not activate it. Check it in Font Book."
        }
    }
}
