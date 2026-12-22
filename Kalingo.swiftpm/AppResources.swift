//
//  AppResources.swift
//  Kalingo
//
//  Created by Kyra Ezikeuzor on 2/28/26.
//

import Foundation

enum AppResources {
    static var bundle: Bundle {
        #if SWIFT_PACKAGE
        return .module
        #else
        return .main
        #endif
    }

    static func findOfflineLessonsJSON() -> URL? {
        let fm = FileManager.default
        guard let root = bundle.resourceURL else { return nil }

        let direct = [
            root.appendingPathComponent("offline_lessons.json"),
            root.appendingPathComponent("Igbo/offline_lessons.json"),
            root.appendingPathComponent("Resources/Igbo/offline_lessons.json")
        ]
        for u in direct where fm.fileExists(atPath: u.path) { return u }

        if let en = fm.enumerator(at: root, includingPropertiesForKeys: nil) {
            for case let u as URL in en where u.lastPathComponent == "offline_lessons.json" {
                return u
            }
        }
        return nil
    }

    static func url(forStorageKey storageKey: String) -> URL? {
        let fm = FileManager.default
        guard let root = bundle.resourceURL else { return nil }

        let key = storageKey.replacingOccurrences(of: "\\", with: "/")
        let direct = [
            root.appendingPathComponent(key),
            root.appendingPathComponent("Igbo").appendingPathComponent(key),
            root.appendingPathComponent("Resources/Igbo").appendingPathComponent(key)
        ]
        for u in direct where fm.fileExists(atPath: u.path) { return u }

        let lowerKey = key.lowercased()
        if let en = fm.enumerator(at: root, includingPropertiesForKeys: nil) {
            for case let u as URL in en where u.path.lowercased().hasSuffix(lowerKey) {
                return u
            }
        }
        return nil
    }
}
