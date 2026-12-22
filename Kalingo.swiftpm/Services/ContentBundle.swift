import Foundation

/// Finds bundled lesson files. A phrase's storage_key is a path inside Resources/Igbo.
enum ContentBundle {
    private static let root: URL? = {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let base = bundle.resourceURL else { return nil }
        return [base.appendingPathComponent("Igbo"), base.appendingPathComponent("Resources/Igbo"), base]
            .first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("offline_lessons.json").path) }
    }()

    static func url(for storageKey: String) -> URL? {
        guard let url = root?.appendingPathComponent(storageKey), FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    static func loadLibrary() throws -> ContentLibrary {
        guard let url = url(for: "offline_lessons.json") else { throw CocoaError(.fileNoSuchFile) }
        return try ContentLibrary(json: Data(contentsOf: url))
    }
}
