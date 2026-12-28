import Foundation

struct Entry: Equatable {
    let url: URL
    let folder: Bool
    var name: String {
        let base = (folder ? url : url.deletingPathExtension()).lastPathComponent
            .replacingOccurrences(of: "_", with: " ")
        let name = base.replacingOccurrences(of: #"^\s*(\d+)[\s.\-]*"#,
            with: folder ? "" : "$1 ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? base : name
    }
}

enum Library {
    static let defaultRoot = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("OneBar/Workflows", isDirectory: true)

    // Read only the open level. Unrelated subtrees can be huge or offline.
    static func children(_ directory: URL) throws -> [Entry] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .isPackageKey]
        let urls = try FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
        return urls.compactMap { url -> Entry? in
            guard let info = try? url.resourceValues(forKeys: keys),
                  info.isSymbolicLink != true, info.isPackage != true else { return nil }
            if info.isDirectory == true { return Entry(url: url, folder: true) }
            guard info.isRegularFile == true, ["md","txt"].contains(url.pathExtension.lowercased()) else { return nil }
            return Entry(url: url, folder: false)
        }.sorted {
            if $0.folder != $1.folder { return $0.folder }
            return $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending
        }
    }

    static func seed(_ root: URL, samples: URL) throws {
        guard !FileManager.default.fileExists(atPath: root.path) else { return }
        try FileManager.default.createDirectory(at: root.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: samples, to: root)
    }

    static func text(_ url: URL) throws -> String {
        let info = try URL(fileURLWithPath: url.path).resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true else { throw CocoaError(.fileReadUnsupportedScheme) }
        let data = try Data(contentsOf: url)
        let value: String?
        if data.starts(with: [0xff,0xfe,0,0]) || data.starts(with: [0,0,0xfe,0xff]) {
            value = String(data: data, encoding: .utf32)
        } else if data.starts(with: [0xff,0xfe]) || data.starts(with: [0xfe,0xff]) {
            value = String(data: data, encoding: .utf16)
        } else {
            value = String(data: data.dropFirst(data.starts(with: [0xef,0xbb,0xbf]) ? 3 : 0), encoding: .utf8)
        }
        guard let value else { throw CocoaError(.fileReadInapplicableStringEncoding) }
        return value
    }
}

struct Preferences: Codable, Equatable {
    var root = Library.defaultRoot
    var delay = 333
    var duration = 333
    var dock = true
    var menu = true
    var quitOnClose = false
    var screenID: UInt32 = 0

    var valid: Bool {
        (0...10000).contains(delay) && (200...5000).contains(duration) && (dock || menu)
    }
    static func load(_ defaults: UserDefaults) -> Preferences {
        guard let data = defaults.data(forKey: "preferences"),
              let p = try? JSONDecoder().decode(Self.self, from: data), p.valid else { return Self() }
        return p
    }
    func save(_ defaults: UserDefaults) throws {
        guard valid else { throw CocoaError(.coderInvalidValue) }
        defaults.set(try JSONEncoder().encode(self), forKey: "preferences")
    }
}

// All levels and the final navigation strip share one animation budget.
struct Retraction {
    var leftAt: TimeInterval?
    mutating func update(now: TimeInterval, blocked: Bool, preferences: Preferences,
                         reducedMotion: Bool = false) -> Double {
        if blocked { leftAt = nil; return 0 }
        if leftAt == nil { leftAt = now }
        let elapsed = (now - leftAt!) * 1000 - Double(preferences.delay)
        guard elapsed >= 0 else { return 0 }
        return reducedMotion ? 1 : min(1, elapsed / Double(preferences.duration))
    }
    static func opacity(progress: Double, levels: Int, depth: Int) -> Double {
        // Navigation depth is -1, branches start at zero.
        let stage = progress * Double(levels + 1) - Double(levels - 1 - depth)
        return pow(1 - max(0, min(1, stage)), 3)
    }
}
