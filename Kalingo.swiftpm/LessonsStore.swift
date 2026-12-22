//
//  LessonsStore.swift
//  kalingo
//
//  Created by Kyra Ezikeuzor on 2/28/26.
//
import Foundation
import Combine

final class LessonStore: ObservableObject {
    @Published private(set) var lessons: [Lesson] = []
    @Published var loadError: String?

    func load() {
        guard let jsonURL = locateOfflineLessonsJSON() else {
            loadError = "offline_lessons.json not found in app bundle."
            print(loadError ?? "")
            debugBundleFiles()
            return
        }

        do {
            let data = try Data(contentsOf: jsonURL)
            lessons = try JSONDecoder().decode([Lesson].self, from: data)
            loadError = nil
            print("Loaded lessons:", lessons.count, "from", jsonURL.path)
        } catch {
            loadError = "Decode failed: \(error.localizedDescription)"
            print(loadError ?? "")
        }
    }

    var categories: [CategorySummary] {
        let grouped = Dictionary(grouping: lessons, by: { $0.categorySlug })
        return grouped.map { slug, rows in
            CategorySummary(slug: slug, name: rows.first?.categoryName ?? slug, count: rows.count)
        }.sorted { $0.name < $1.name }
    }

    func lessons(in categorySlug: String) -> [Lesson] {
        lessons.filter { $0.categorySlug == categorySlug }
    }

    private func locateOfflineLessonsJSON() -> URL? {
        let fm = FileManager.default
        let fileName = "offline_lessons.json"

        var bundles: [Bundle] = [Bundle.main]
        #if SWIFT_PACKAGE
        bundles.append(.module)
        #endif

        for bundle in bundles {
            guard let root = bundle.resourceURL else { continue }

            let directCandidates = [
                root.appendingPathComponent("Resources/Igbo/\(fileName)"),
                root.appendingPathComponent("Igbo/\(fileName)"),
                root.appendingPathComponent(fileName)
            ]
            for u in directCandidates where fm.fileExists(atPath: u.path) {
                return u
            }

            if let en = fm.enumerator(at: root, includingPropertiesForKeys: nil) {
                for case let u as URL in en {
                    if u.lastPathComponent.lowercased() == fileName {
                        return u
                    }
                }
            }
        }
        return nil
    }

    private func debugBundleFiles() {
        guard let root = Bundle.main.resourceURL else { return }
        print("Bundle root:", root.path)
        if let files = try? FileManager.default.subpathsOfDirectory(atPath: root.path) {
            print("Bundle contains \(files.count) files. First 80:")
            for p in files.prefix(80) { print("-", p) }
        }
    }
}
