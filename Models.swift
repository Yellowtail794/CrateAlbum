import Foundation
import AppKit
import AVFoundation

enum ReleaseKind: String, Codable, CaseIterable, Identifiable {
    case album = "Album", ep = "EP", single = "Single"
    var id: String { rawValue }
}

struct Track: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var projectPath: String?   // .flp or .logicx
    var audioPath: String?     // bounced/exported audio

    var dawName: String? {
        guard let p = projectPath else { return nil }
        return p.lowercased().hasSuffix(".flp") ? "FL Studio" : "Logic Pro"
    }
}

struct Release: Identifiable, Codable, Hashable {
    var id = UUID()
    var title = "Untitled"
    var artist = ""
    var kind: ReleaseKind = .ep
    var coverPath: String?
    var tracks: [Track] = []
}

@MainActor
final class Library: ObservableObject {
    @Published var releases: [Release] = [] { didSet { save() } }

    static let audioExts: Set<String> = ["wav", "mp3", "aif", "aiff", "m4a", "flac"]
    static let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Crate", isDirectory: true)
    private var file: URL { Self.dir.appendingPathComponent("library.json") }

    init() {
        try? FileManager.default.createDirectory(at: Self.dir.appendingPathComponent("covers"),
                                                 withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: file),
           let saved = try? JSONDecoder().decode([Release].self, from: data) { releases = saved }
    }

    func save() { try? JSONEncoder().encode(releases).write(to: file) }

    /// Turns a dropped file into a track. Projects get their newest matching bounce attached.
    static func makeTrack(from url: URL) -> Track? {
        let ext = url.pathExtension.lowercased()
        let name = url.deletingPathExtension().lastPathComponent
        if audioExts.contains(ext) { return Track(title: name, audioPath: url.path) }
        guard ext == "flp" || ext == "logicx" else { return nil }
        return Track(title: name, projectPath: url.path, audioPath: findBounce(for: url)?.path)
    }

    /// Looks for audio named like the project: Logic's "Bounces" folder first, then the project's folder.
    static func findBounce(for project: URL) -> URL? {
        let name = project.deletingPathExtension().lastPathComponent.lowercased()
        let parent = project.deletingLastPathComponent()
        var dirs = [parent]
        if project.pathExtension.lowercased() == "logicx" { dirs.insert(parent.appendingPathComponent("Bounces"), at: 0) }
        var best: (url: URL, date: Date)?
        for dir in dirs {
            let items = (try? FileManager.default.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for f in items where audioExts.contains(f.pathExtension.lowercased())
                && f.deletingPathExtension().lastPathComponent.lowercased().hasPrefix(name) {
                let d = (try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                if best == nil || d > best!.date { best = (f, d) }
            }
        }
        return best?.url
    }

    func setCover(_ url: URL, for id: UUID) {
        guard let i = releases.firstIndex(where: { $0.id == id }) else { return }
        let dest = Self.dir.appendingPathComponent("covers/\(id.uuidString).\(url.pathExtension)")
        try? FileManager.default.removeItem(at: dest)
        guard (try? FileManager.default.copyItem(at: url, to: dest)) != nil else { return }
        releases[i].coverPath = dest.path
    }

    /// Writes "Artist - Title/" with cover.ext and "01 Track.wav"-style numbered audio.
    func export(_ r: Release, to dest: URL) {
        let fm = FileManager.default
        let clean = { (s: String) in s.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-") }
        let folder = dest.appendingPathComponent(clean(r.artist.isEmpty ? r.title : "\(r.artist) - \(r.title)"))
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        if let c = r.coverPath {
            let src = URL(fileURLWithPath: c)
            try? fm.copyItem(at: src, to: folder.appendingPathComponent("cover.\(src.pathExtension)"))
        }
        for (i, t) in r.tracks.enumerated() {
            guard let a = t.audioPath else { continue }
            let src = URL(fileURLWithPath: a)
            let name = String(format: "%02d ", i + 1) + clean(t.title) + "." + src.pathExtension
            try? fm.copyItem(at: src, to: folder.appendingPathComponent(name))
        }
        NSWorkspace.shared.activateFileViewerSelecting([folder])
    }
}

@MainActor
final class Player: ObservableObject {
    @Published var playing: UUID?
    private var audio: AVAudioPlayer?

    func toggle(_ t: Track) {
        if playing == t.id { audio?.stop(); playing = nil; return }
        guard let p = t.audioPath, let a = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: p)) else {
            NSSound.beep(); return
        }
        audio?.stop(); audio = a; a.play(); playing = t.id
    }
}
