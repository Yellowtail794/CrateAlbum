import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var lib: Library
    @State private var selection: UUID?

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(lib.releases) { r in
                    HStack(spacing: 10) {
                        Cover(path: r.coverPath, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.title).fontWeight(.semibold).lineLimit(1)
                            Text("\(r.kind.rawValue), \(r.tracks.count) tracks")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .tag(r.id)
                    .contextMenu {
                        Button("Delete Release", role: .destructive) { lib.releases.removeAll { $0.id == r.id } }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 260)
            .toolbar {
                Button { let r = Release(); lib.releases.append(r); selection = r.id }
                label: { Label("New Release", systemImage: "plus") }
            }
        } detail: {
            if let i = lib.releases.firstIndex(where: { $0.id == selection }) {
                ReleaseView(release: $lib.releases[i])
            } else {
                ContentUnavailableView("No release selected", systemImage: "opticaldisc",
                    description: Text("Click + to start an album, EP or single."))
            }
        }
    }
}

struct Cover: View {
    let path: String?
    let size: CGFloat
    var body: some View {
        Group {
            if let p = path, let img = NSImage(contentsOfFile: p) {
                Image(nsImage: img).resizable().scaledToFill()
            } else {
                ZStack {
                    Color.secondary.opacity(0.15)
                    Image(systemName: "photo").font(.system(size: size / 4)).foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size / 20))
        .shadow(color: .black.opacity(size > 100 ? 0.3 : 0), radius: 12, y: 6)
    }
}

struct ReleaseView: View {
    @Binding var release: Release
    @EnvironmentObject var lib: Library
    @EnvironmentObject var player: Player

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .bottom, spacing: 24) {
                Cover(path: release.coverPath, size: 220)
                    .onTapGesture(perform: pickCover)
                    .dropDestination(for: URL.self) { urls, _ in
                        guard let u = urls.first else { return false }
                        lib.setCover(u, for: release.id); return true
                    }
                    .help("Click or drop an image to set cover art")
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Type", selection: $release.kind) {
                        ForEach(ReleaseKind.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 220)
                    TextField("Title", text: $release.title)
                        .font(.system(size: 40, weight: .heavy)).textFieldStyle(.plain)
                    TextField("Artist", text: $release.artist)
                        .font(.title2).textFieldStyle(.plain).foregroundStyle(.secondary)
                    HStack {
                        Button("Add Tracks…", action: pickTracks)
                        Button("Export Release…", action: exportRelease).disabled(release.tracks.isEmpty)
                    }
                }
            }

            List {
                ForEach($release.tracks) { $track in
                    TrackRow(track: $track,
                             number: (release.tracks.firstIndex(of: track) ?? 0) + 1,
                             onRemove: { release.tracks.removeAll { $0.id == track.id } })
                }
                .onMove { release.tracks.move(fromOffsets: $0, toOffset: $1) }
            }
            .overlay {
                if release.tracks.isEmpty {
                    Text("Drop .flp, .logicx or audio files here")
                        .font(.title3).foregroundStyle(.secondary)
                }
            }
            .dropDestination(for: URL.self) { urls, _ in add(urls); return true }
        }
        .padding(28)
    }

    private func add(_ urls: [URL]) {
        release.tracks += urls.compactMap(Library.makeTrack)
    }

    private func pickTracks() {
        let p = NSOpenPanel()
        p.allowsMultipleSelection = true
        p.canChooseDirectories = false
        p.treatsFilePackagesAsDirectories = false
        p.allowedContentTypes = (["flp", "logicx"] + Library.audioExts).compactMap { UTType(filenameExtension: $0) }
        if p.runModal() == .OK { add(p.urls) }
    }

    private func pickCover() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.image]
        if p.runModal() == .OK, let u = p.url { lib.setCover(u, for: release.id) }
    }

    private func exportRelease() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.prompt = "Export Here"
        if p.runModal() == .OK, let u = p.url { lib.export(release, to: u) }
    }
}

struct TrackRow: View {
    @Binding var track: Track
    let number: Int
    let onRemove: () -> Void
    @EnvironmentObject var player: Player

    var body: some View {
        HStack(spacing: 12) {
            Text("\(number)").monospacedDigit().foregroundStyle(.secondary).frame(width: 22, alignment: .trailing)
            Button { player.toggle(track) } label: {
                Image(systemName: player.playing == track.id ? "stop.fill" : "play.fill")
            }
            .buttonStyle(.borderless)
            .disabled(track.audioPath == nil)
            TextField("Track title", text: $track.title).textFieldStyle(.plain)
            Spacer()
            if track.audioPath == nil {
                Button("Attach bounce…", action: attachAudio).controlSize(.small)
            }
            if let daw = track.dawName, let p = track.projectPath {
                Button(daw) { NSWorkspace.shared.open(URL(fileURLWithPath: p)) }
                    .controlSize(.small)
                    .help("Open the project in \(daw)")
            }
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button("Replace Audio…", action: attachAudio)
            if let p = track.projectPath {
                Button("Find Latest Bounce") {
                    track.audioPath = Library.findBounce(for: URL(fileURLWithPath: p))?.path ?? track.audioPath
                }
                Button("Show Project in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)])
                }
            }
            Divider()
            Button("Remove Track", role: .destructive, action: onRemove)
        }
    }

    private func attachAudio() {
        let p = NSOpenPanel()
        p.allowedContentTypes = Library.audioExts.compactMap { UTType(filenameExtension: $0) }
        if p.runModal() == .OK, let u = p.url { track.audioPath = u.path }
    }
}
