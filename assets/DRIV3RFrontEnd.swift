// MARK: - DRIV3R first screen (added by the DRIV3R overlay of the wipport build workflow, 2026-12-19)
// Modified BCD Material (GPL-3.0 section 5): this block was appended to BCDAddGameLive.swift by the build workflow.
// It replaces BCD's library screen with one DRIV3R screen: it looks in drive_c for the game's program, adds it to the
// library, and starts it through the same launch path as Play. BCD's own screen stays reachable by pressing and
// holding the title for two seconds (test builds only: JIT setup and error details live there).
// Stage 3a (v59) adds a disc-image option that only READS the disc's top level and reports what it found.
// v117 adds "Add Definitive Edition files": merges the mod's "Definitive Edition" folder over drive_c/DRIV3R.

/// Progress line for the long install (written from background work, shown on the install screen).
@MainActor final class DRIV3RWorkStatus: ObservableObject {
    static let shared = DRIV3RWorkStatus()
    @Published var text = ""
}

/// Remembers that the game already started once in this run, so that leaving the game does not start it again.
enum DRIV3RRun {
    static var autoStarted = false
}

enum DRIV3RMergeError: LocalizedError {
    case noGame
    case notTheMod
    case conflict(String)
    case nothingCopied

    var errorDescription: String? {
        switch self {
        case .noGame: return "The DRIV3R folder was not found. Install the game from the disc first."
        case .notTheMod: return "That folder does not hold the Definitive Edition files (Driv3r Definitive Edition.exe was not found). Choose the folder you unpacked from the download."
        case .conflict(let name): return "The game has a folder with the same name as the file " + name + "."
        case .nothingCopied: return "That folder has no files to add."
        }
    }
}

enum DRIV3RFinder {
    /// The game's program inside drive_c (at most five folders deep). The Definitive Edition's own program wins
    /// over the plain Driv3r.exe. Runs off the main thread.
    static func find() -> URL? {
        let root = LibraryModel.drive
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                                          options: [.skipsHiddenFiles]) else { return nil }
        var best: URL?
        var bestScore = 0
        while let item = walker.nextObject() as? URL {
            let name = item.lastPathComponent.lowercased()
            let isFolder = (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            if isFolder {
                let system = walker.level == 1 && ["windows", "program files", "program files (x86)", "users", "programdata"].contains(name)
                if system || walker.level >= 5 { walker.skipDescendants() }
                continue
            }
            guard name.hasPrefix("driv3r"), name.hasSuffix(".exe") else { continue }
            let score = name.contains("definitive") ? 2 : 1
            if score > bestScore { best = item; bestScore = score }
        }
        return best
    }

    /// Copies the folder the player chose into drive_c under its own name (a number is added if that name is taken).
    static func copyFolder(from source: URL, into drive: URL) throws -> URL {
        let files = FileManager.default
        var target = drive.appendingPathComponent(source.lastPathComponent, isDirectory: true)
        var number = 2
        while files.fileExists(atPath: target.path) {
            target = drive.appendingPathComponent("\(source.lastPathComponent) \(number)", isDirectory: true)
            number += 1
        }
        try files.copyItem(at: source, to: target)
        return target
    }

    /// True for the Definitive Edition's own program name (compared without regard to upper or lower case).
    private static func isModProgram(_ fileName: String) -> Bool {
        let name = fileName.lowercased()
        return name.hasPrefix("driv3r") && name.hasSuffix(".exe") && name.contains("definitive")
    }

    private static func subfolders(of folder: URL) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey],
                                                                  options: [.skipsHiddenFiles])) ?? []
        return items.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false }
    }

    private static func holdsModProgram(_ folder: URL) -> Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names where isModProgram(name) { return true }
        return false
    }

    /// The folder that holds the mod's files: the chosen folder itself, or a folder inside it (up to two levels down)
    /// that contains Driv3r Definitive Edition.exe. A folder named "Definitive Edition" is tried first, so the mod's
    /// optional add-on folders are never used. Returns nil when no such folder exists.
    static func locateMod(in picked: URL) -> URL? {
        var candidates: [URL] = [picked]
        let children = subfolders(of: picked)
        candidates += children.filter { $0.lastPathComponent.lowercased() == "definitive edition" }
        candidates += children
        for child in children { candidates += subfolders(of: child) }
        for candidate in candidates where holdsModProgram(candidate) { return candidate }
        return nil
    }

    /// Lays the Definitive Edition's files over the installed game (drive_c/DRIV3R). Files with the same name are
    /// replaced (names are compared without regard to upper or lower case); nothing else is deleted. Runs off the main thread.
    static func mergeFolder(from picked: URL, into drive: URL) throws -> URL {
        let files = FileManager.default
        let game = drive.appendingPathComponent("DRIV3R", isDirectory: true)
        var gameIsFolder: ObjCBool = false
        guard files.fileExists(atPath: game.path, isDirectory: &gameIsFolder), gameIsFolder.boolValue else {
            throw DRIV3RMergeError.noGame
        }
        guard let source = locateMod(in: picked) else { throw DRIV3RMergeError.notTheMod }
        var copied = 0
        try mergeContents(of: source, into: game, copied: &copied)
        guard copied > 0 else { throw DRIV3RMergeError.nothingCopied }
        return game
    }

    private static func mergeContents(of source: URL, into target: URL, copied: inout Int) throws {
        let files = FileManager.default
        var existing: [String: String] = [:]
        for name in (try? files.contentsOfDirectory(atPath: target.path)) ?? [] {
            existing[name.lowercased()] = name
        }
        let items = try files.contentsOfDirectory(at: source, includingPropertiesForKeys: [.isDirectoryKey],
                                                  options: [.skipsHiddenFiles])
        for item in items {
            let name = item.lastPathComponent
            guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else { continue }
            let isFolder = (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            let destination = target.appendingPathComponent(existing[name.lowercased()] ?? name, isDirectory: isFolder)
            if isFolder {
                try files.createDirectory(at: destination, withIntermediateDirectories: true)
                try mergeContents(of: item, into: destination, copied: &copied)
            } else {
                var destinationIsFolder: ObjCBool = false
                if files.fileExists(atPath: destination.path, isDirectory: &destinationIsFolder) {
                    if destinationIsFolder.boolValue { throw DRIV3RMergeError.conflict(name) }
                    try files.removeItem(at: destination)
                }
                try files.copyItem(at: item, to: destination)
                copied += 1
            }
        }
    }
}

// MARK: - Disc image reader (Stage 3a: reads a disc image in place; nothing is copied, installed or extracted)

enum DRIV3RDiscError: LocalizedError {
    case unreadable
    case notADisc
    case invalidEntry
    case missingFiles([String])

    var errorDescription: String? {
        switch self {
        case .unreadable: return "That file could not be opened."
        case .notADisc: return "That file is not a disc image this app can read."
        case .invalidEntry: return "The disc contains an invalid or incomplete installer file."
        case .missingFiles(let names): return "The disc is missing required installer files: " + names.joined(separator: ", ") + "."
        }
    }
}

struct DRIV3RDiscEntry {
    let name: String
    let isFolder: Bool
    let extent: UInt64
    let size: UInt64
}

/// A disc image read where it lies (ISO 9660; Joliet long names when the disc has them). Reads small pieces only.
final class DRIV3RDisc {
    private let file: FileHandle
    private let fileSize: UInt64
    private(set) var label = ""
    /// Disc labels are padded with spaces (and, on Joliet discs, sometimes with zero characters).
    static let padding = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{0}"))
    private(set) var joliet = false
    private(set) var rootExtent: UInt64 = 0
    private(set) var rootSize: UInt64 = 0

    init(url: URL) throws {
        guard let handle = try? FileHandle(forReadingFrom: url) else { throw DRIV3RDiscError.unreadable }
        file = handle
        fileSize = try handle.seekToEnd()
        try handle.seek(toOffset: 0)
        var primary: [UInt8]?
        var supplementary: [UInt8]?
        var sector: UInt64 = 16
        while sector < 48 {
            guard let block = try? read(at: sector * 2048, count: 2048) else { break }
            let isVolumeDescriptor = block[1] == 0x43 && block[2] == 0x44 && block[3] == 0x30 && block[4] == 0x30 && block[5] == 0x31
            if !isVolumeDescriptor { break }
            if block[0] == 255 { break }
            if block[0] == 1 && primary == nil { primary = block }
            if block[0] == 2 && supplementary == nil {
                let escapes = block[88] == 0x25 && block[89] == 0x2F && (block[90] == 0x40 || block[90] == 0x43 || block[90] == 0x45)
                if escapes { supplementary = block }
            }
            sector += 1
        }
        guard let chosen = supplementary ?? primary else { throw DRIV3RDiscError.notADisc }
        joliet = supplementary != nil
        rootExtent = DRIV3RDisc.number(chosen, 156 + 2)
        rootSize = DRIV3RDisc.number(chosen, 156 + 10)
        let labelBytes = Array(chosen[40..<72])
        if joliet {
            label = (String(data: Data(labelBytes), encoding: .utf16BigEndian) ?? "").trimmingCharacters(in: DRIV3RDisc.padding)
        } else {
            label = (String(bytes: labelBytes, encoding: .ascii) ?? "").trimmingCharacters(in: DRIV3RDisc.padding)
        }
        if rootExtent == 0 || rootSize == 0 { throw DRIV3RDiscError.notADisc }
    }

    deinit { try? file.close() }

    private func read(at offset: UInt64, count: Int) throws -> [UInt8] {
        guard count >= 0, offset <= fileSize, UInt64(count) <= fileSize - offset else {
            throw DRIV3RDiscError.notADisc
        }
        try file.seek(toOffset: offset)
        guard let data = try file.read(upToCount: count), data.count == count else { throw DRIV3RDiscError.notADisc }
        return [UInt8](data)
    }

    /// Copies one top-level ISO file in bounded chunks; no installer is executed.
    func copy(_ entry: DRIV3RDiscEntry, to destination: URL) throws {
        let (offset, overflow) = entry.extent.multipliedReportingOverflow(by: 2048)
        guard !entry.isFolder, !overflow, offset <= fileSize, entry.size <= fileSize - offset else {
            throw DRIV3RDiscError.invalidEntry
        }
        guard FileManager.default.createFile(atPath: destination.path, contents: nil) else {
            throw DRIV3RDiscError.unreadable
        }
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }
        try file.seek(toOffset: offset)
        var remaining = entry.size
        var written: UInt64 = 0
        while remaining > 0 {
            let chunk = Int(min(remaining, 1024 * 1024))
            try autoreleasepool {
                guard let data = try file.read(upToCount: chunk), data.count == chunk else {
                    throw DRIV3RDiscError.notADisc
                }
                try output.write(contentsOf: data)
            }
            remaining -= UInt64(chunk)
            written += UInt64(chunk)
            if written % (256 * 1024 * 1024) == 0 { DRIV3RTrace.log("disc copy " + destination.lastPathComponent + " " + String(written / 1_048_576) + " MB") }
        }
    }

    /// A 32-bit number stored little-endian (the first of the two copies ISO 9660 keeps of each number).
    private static func number(_ bytes: [UInt8], _ at: Int) -> UInt64 {
        let low = UInt64(bytes[at])
        let second = UInt64(bytes[at + 1]) << 8
        let third = UInt64(bytes[at + 2]) << 16
        let high = UInt64(bytes[at + 3]) << 24
        return low | second | third | high
    }

    /// The entries of one folder (extent and size come from its parent's record; the root's are in the header).
    func list(extent: UInt64, size: UInt64) throws -> [DRIV3RDiscEntry] {
        guard size > 0, size <= 16 * 1024 * 1024 else { return [] }
        let (offset, overflow) = extent.multipliedReportingOverflow(by: 2048)
        guard !overflow else { throw DRIV3RDiscError.notADisc }
        let bytes = try read(at: offset, count: Int(size))
        var entries: [DRIV3RDiscEntry] = []
        var position = 0
        while position < bytes.count {
            let length = Int(bytes[position])
            if length == 0 {
                position = (position / 2048 + 1) * 2048   // records never cross a sector: skip the padding
                continue
            }
            if length < 34 || position + length > bytes.count { break }
            let nameLength = Int(bytes[position + 32])
            if 33 + nameLength > length { break }
            let flags = bytes[position + 25]
            let start = position + 33
            let nameBytes = Array(bytes[start..<(start + nameLength)])
            let recordExtent = DRIV3RDisc.number(bytes, position + 2)
            let recordSize = DRIV3RDisc.number(bytes, position + 10)
            position += length
            if nameLength == 1 && nameBytes[0] <= 1 { continue }   // "." and ".."
            var name: String
            if joliet {
                name = String(data: Data(nameBytes), encoding: .utf16BigEndian) ?? ""
            } else {
                name = String(bytes: nameBytes, encoding: .ascii) ?? ""
            }
            if let semicolon = name.firstIndex(of: ";") { name = String(name[..<semicolon]) }
            if name.hasSuffix(".") { name.removeLast() }
            entries.append(DRIV3RDiscEntry(name: name, isFolder: (flags & 2) != 0,
                                           extent: recordExtent, size: recordSize))
        }
        return entries
    }

    func rootEntries() throws -> [DRIV3RDiscEntry] { try list(extent: rootExtent, size: rootSize) }
}

enum DRIV3RDiscCheck {
    /// The installer files seen at the top of the European retail disc (USER-SUPPLIED listing, handoff v47). A good-faith
    /// match to tell the player what was found: NOT a proof of ownership, and nothing is bypassed.
    static let expected = ["setup.exe", "data1.hdr", "data1.cab", "data2.cab", "data3.cab", "data4.cab",
                           "data5.cab", "data6.cab", "data7.cab", "layout.bin"]

    struct Report: Sendable {
        let label: String
        let fileCount: Int
        let missing: [String]
        var recognised: Bool { missing.isEmpty }
        var summary: String {
            if recognised {
                return "Disc found" + (label.isEmpty ? "" : " (" + label + ")") + ": the game's installer files are all there. Ready to install." 
            }
            return "That disc has " + String(fileCount) + " files at the top, but these were not found: " + missing.joined(separator: ", ") + "."
        }
    }

    /// Reads the disc image's top level only (runs off the main thread).
    static func inspect(_ url: URL) throws -> Report {
        let disc = try DRIV3RDisc(url: url)
        let top = try disc.rootEntries()
        let names = Set(top.filter { !$0.isFolder }.map { $0.name.lowercased() })
        let missing = expected.filter { !names.contains($0) }
        return Report(label: disc.label, fileCount: names.count, missing: missing)
    }

    /// Copies only the retail disc's cabinet set to a private working folder for Unshield.
    static func extractCabinetFiles(from url: URL, to destination: URL) throws {
        let disc = try DRIV3RDisc(url: url)
        let top = try disc.rootEntries()
        let byName = Dictionary(top.filter { !$0.isFolder }.map { ($0.name.lowercased(), $0) },
                                uniquingKeysWith: { first, _ in first })
        let missing = expected.filter { byName[$0.lowercased()] == nil }
        guard missing.isEmpty else { throw DRIV3RDiscError.missingFiles(missing) }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        var totalCabinetBytes: UInt64 = 0
        for name in ["data1.hdr", "data1.cab", "data2.cab", "data3.cab", "data4.cab",
                     "data5.cab", "data6.cab", "data7.cab"] {
            guard let entry = byName[name.lowercased()] else { throw DRIV3RDiscError.missingFiles([name]) }
            let limit: UInt64 = name == "data1.hdr" ? 64 * 1024 * 1024 : 4 * 1024 * 1024 * 1024
            guard entry.size > 0, entry.size <= limit else { throw DRIV3RDiscError.invalidEntry }
            let (nextTotal, overflow) = totalCabinetBytes.addingReportingOverflow(entry.size)
            guard !overflow, nextTotal <= 8 * 1024 * 1024 * 1024 else {
                throw DRIV3RDiscError.invalidEntry
            }
            totalCabinetBytes = nextTotal
            try disc.copy(entry, to: destination.appendingPathComponent(name))
        }
    }

    /// What the file picker offers for a disc image (every file stays pickable: iOS may not know the .iso type).
    static var pickerTypes: [UTType] {
        var types: [UTType] = []
        if let iso = UTType(filenameExtension: "iso") { types.append(iso) }
        types.append(.data)
        return types
    }
}

enum DRIV3RPhase { case looking, missing, copying, reading, installing, merging, working, ready }

@MainActor struct DRIV3RFrontEnd<Fallback: View>: View {
    let play: (LibraryEntry) -> Void
    let fallback: () -> Fallback
    @ObservedObject private var library = LibraryModel.shared
    @ObservedObject private var status = DRIV3RWorkStatus.shared
    @State private var phase: DRIV3RPhase = .looking
    @State private var program: URL?
    @State private var note = ""
    @State private var technical = false
    @State private var picking = false
    @State private var pickingDisc = false
    @State private var pickingMod = false
    @State private var discNote = ""
    @State private var discOK = false
    @State private var discURL: URL?

    init(play: @escaping (LibraryEntry) -> Void, @ViewBuilder fallback: @escaping () -> Fallback) {
        self.play = play
        self.fallback = fallback
    }

    var body: some View {
        if technical {
            fallback()
        } else {
            screen
        }
    }

    private var screen: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 22) {
                Spacer()
                Text("DRIV3R")
                    .font(.system(size: 54, weight: .heavy))
                    .tracking(4)
                    .foregroundStyle(.white)
                    .onLongPressGesture(minimumDuration: 2) { technical = true }
                content
                Spacer()
            }
            .padding(32)
            .frame(maxWidth: 520)
        }
        .preferredColorScheme(.dark)
        .toolbar(.hidden, for: .navigationBar)
        .task { await look(autoStart: true) }
        .fileImporter(isPresented: $picking, allowedContentTypes: pickingDisc ? DRIV3RDiscCheck.pickerTypes : [.folder], allowsMultipleSelection: false) { result in
            receive(result)
        }
        .alert("DRIV3R", isPresented: Binding<Bool>(get: { library.error != nil },
                                                      set: { if !$0 { library.error = nil } })) {
            Button("OK", role: .cancel) { library.error = nil }
        } message: {
            Text(library.error ?? "")
        }
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .looking:
            ProgressView().tint(.white)
            Text("Getting ready").foregroundStyle(.white.opacity(0.7))
        case .copying:
            ProgressView().tint(.white)
            Text("Copying your game files. This can take several minutes. Keep the app open.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.7))
        case .reading:
            ProgressView().tint(.white)
            Text("Reading the disc image.").foregroundStyle(.white.opacity(0.7))
        case .installing:
            ProgressView().tint(.white)
            Text("Installing DRIV3R from the disc. This can take several minutes. Keep the app open.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.7))
        case .merging:
            ProgressView().tint(.white)
            Text("Adding the Definitive Edition files. This can take several minutes. Keep the app open.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.7))
        case .working:
            ProgressView().tint(.white)
            Text(status.text.isEmpty ? "Starting" : status.text)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.7))
            Text("This takes a while and needs about 9 GB of free storage. Keep the app open.")
                .font(.footnote).multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.5))
        case .missing:
            Text("Add your game files to begin.")
                .foregroundStyle(.white.opacity(0.85))
            if !discNote.isEmpty {
                Text(discNote).font(.footnote).multilineTextAlignment(.center)
                    .foregroundStyle(discOK ? Color.green.opacity(0.9) : Color.orange.opacity(0.9))
            }
            if !note.isEmpty {
                Text(note).font(.footnote).multilineTextAlignment(.center).foregroundStyle(.red.opacity(0.9))
            }
            if discOK {
                Button("Install game (downloads the Definitive Edition, 2.7 GB)") { installAll() }
                    .buttonStyle(.borderedProminent).tint(.red)
                Button("Install from disc only (no download)") { installDisc() }
                    .foregroundStyle(.white.opacity(0.85))
            }
            Button("Add Definitive Edition files") { pickingDisc = false; pickingMod = true; picking = true }
                .buttonStyle(.borderedProminent).tint(.red)
            Button("Choose game folder") { pickingDisc = false; pickingMod = false; picking = true }
                .buttonStyle(.bordered).tint(.white)
            Button("Choose disc image (ISO)") { pickingDisc = true; pickingMod = false; picking = true }
                .foregroundStyle(.white.opacity(0.85))
            Button("Check again") { Task { await look(autoStart: false) } }
                .foregroundStyle(.white.opacity(0.7))
        case .ready:
            if library.startingJIT != nil {
                ProgressView().tint(.white)
                Text("Starting").foregroundStyle(.white.opacity(0.7))
            } else {
                Button("Play") { start() }
                    .buttonStyle(.borderedProminent).tint(.red)
                    .controlSize(.large)
            }
        }
    }

    /// Looks for the game; starts it once per run when found.
    @MainActor private func look(autoStart: Bool) async {
        phase = .looking
        let found = await Task.detached(priority: .userInitiated) { DRIV3RFinder.find() }.value
        guard let found else { phase = .missing; return }
        program = found
        phase = .ready
        if autoStart, !DRIV3RRun.autoStarted, library.current == nil {
            try? await Task.sleep(nanoseconds: 800_000_000)   // let the app finish its own start-up first
            if library.current == nil { start() }
        }
    }

    /// The library entry for the program: the one already there, else a new one named DRIV3R.
    @MainActor private func entry(for exe: URL) -> LibraryEntry? {
        do {
            let found = try LibraryModel.inspect(exe)
            if let known = library.entries.first(where: {
                $0.desktop != true && $0.steamAppID == nil && $0.relativePath.lowercased() == found.relativePath.lowercased()
            }) { return known }
            var fresh = found
            fresh.title = "DRIV3R"
            library.save(fresh)
            return library.entries.first(where: { $0.id == fresh.id })
        } catch {
            library.error = error.localizedDescription
            return nil
        }
    }

    @MainActor private func start() {
        guard let exe = program, let entry = entry(for: exe) else { return }
        DRIV3RRun.autoStarted = true
        play(entry)
    }

    /// Mod-first install: downloads and unpacks the Definitive Edition, then adds the disc files it does not have.
    @MainActor private func installAll() {
        guard let source = discURL else { return }
        let scoped = source.startAccessingSecurityScopedResource()
        let drive = LibraryModel.drive
        note = ""
        status.text = "Starting"
        phase = .working
        Task {
            let outcome: Result<URL, Error> = await Task.detached(priority: .userInitiated) { () async -> Result<URL, Error> in
                do {
                    let report: @Sendable (String) -> Void = { text in
                        Task { @MainActor in DRIV3RWorkStatus.shared.text = text }
                    }
                    return .success(try await DRIV3RModFirst.install(from: source, into: drive, report: report))
                } catch {
                    return .failure(error)
                }
            }.value
            if scoped { source.stopAccessingSecurityScopedResource() }
            switch outcome {
            case .success:
                discNote = "Game files installed."
                discOK = false
                await look(autoStart: true)
                if program == nil {
                    note = "The game files were installed, but its program was not found."
                    phase = .missing
                }
            case .failure(let error):
                note = "Installation failed: " + error.localizedDescription
                phase = .missing
            }
        }
    }

    /// Extracts the ISO cabinet files, unpacks the game's files and registers the resulting program.
    @MainActor private func installDisc() {
        guard let source = discURL else { return }
        let scoped = source.startAccessingSecurityScopedResource()
        let drive = LibraryModel.drive
        note = ""
        phase = .installing
        Task {
            let outcome: Result<URL, Error> = await Task.detached(priority: .userInitiated) {
                Result { try DRIV3RInstallShield.install(from: source, into: drive) }
            }.value
            if scoped { source.stopAccessingSecurityScopedResource() }
            switch outcome {
            case .success:
                discNote = "Game files installed."
                discOK = false
                await look(autoStart: true)
                if program == nil {
                    discNote = "Game files installed. Next, add the Definitive Edition files."
                    phase = .missing
                }
            case .failure(let error):
                note = "Installation failed: " + error.localizedDescription
                phase = .missing
            }
        }
    }

    @MainActor private func receiveDisc(_ result: Result<[URL], Error>) {
        discOK = false
        discURL = nil
        switch result {
        case .failure(let error):
            note = error.localizedDescription
        case .success(let urls):
            guard let source = urls.first else { return }
            let scoped = source.startAccessingSecurityScopedResource()
            note = ""
            discNote = ""
            phase = .reading
            Task {
                let outcome: Result<DRIV3RDiscCheck.Report, Error> = await Task.detached(priority: .userInitiated) {
                    Result { try DRIV3RDiscCheck.inspect(source) }
                }.value
                if scoped { source.stopAccessingSecurityScopedResource() }
                switch outcome {
                case .success(let report):
                    discNote = report.summary
                    discOK = report.recognised
                    discURL = report.recognised ? source : nil
                case .failure(let error):
                    note = error.localizedDescription
                }
                phase = .missing
            }
        }
    }

    /// Merges the unpacked Definitive Edition download over the installed game, then looks for the program again.
    @MainActor private func receiveMod(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            note = error.localizedDescription
        case .success(let urls):
            guard let source = urls.first else { return }
            let scoped = source.startAccessingSecurityScopedResource()
            let drive = LibraryModel.drive
            note = ""
            discNote = ""
            phase = .merging
            Task {
                let outcome: Result<URL, Error> = await Task.detached(priority: .userInitiated) {
                    Result { try DRIV3RFinder.mergeFolder(from: source, into: drive) }
                }.value
                if scoped { source.stopAccessingSecurityScopedResource() }
                switch outcome {
                case .success:
                    await look(autoStart: true)
                    if program == nil { note = "The Definitive Edition files were added, but its program was not found." }
                case .failure(let error):
                    note = "The Definitive Edition files could not be added: " + error.localizedDescription
                    phase = .missing
                }
            }
        }
    }

    @MainActor private func receive(_ result: Result<[URL], Error>) {
        if pickingDisc {
            pickingDisc = false
            receiveDisc(result)
            return
        }
        if pickingMod {
            pickingMod = false
            receiveMod(result)
            return
        }
        switch result {
        case .failure(let error):
            note = error.localizedDescription
        case .success(let urls):
            guard let source = urls.first else { return }
            let scoped = source.startAccessingSecurityScopedResource()
            let drive = LibraryModel.drive
            note = ""
            phase = .copying
            Task {
                let outcome: Result<URL, Error> = await Task.detached(priority: .userInitiated) {
                    Result { try DRIV3RFinder.copyFolder(from: source, into: drive) }
                }.value
                if scoped { source.stopAccessingSecurityScopedResource() }
                switch outcome {
                case .success:
                    await look(autoStart: true)
                    if program == nil { note = "The program DRIV3R needs was not found in that folder." }
                case .failure(let error):
                    note = "The files could not be copied: " + error.localizedDescription
                    phase = .missing
                }
            }
        }
    }
}
