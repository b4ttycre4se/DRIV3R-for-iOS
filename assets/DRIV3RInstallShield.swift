// SPDX-License-Identifier: GPL-3.0-only
// DRIV3R InstallShield extraction bridge. The installer executable is never run.

import Foundation
import CryptoKit
import os

/// Progress trace for the long install: one line per stage in Documents/driv3r-trace.txt (readable in the Files app),
/// with the memory iOS still allows this app. Written straight to the file, so it survives a crash or kill.
enum DRIV3RTrace {
    static func log(_ text: String) {
        let available = Int(os_proc_available_memory()) / 1_048_576
        let line = ISO8601DateFormatter().string(from: Date()) + " avail=" + String(available) + "MB " + text + "\n"
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let url = folder.appendingPathComponent("driv3r-trace.txt")
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(line.utf8))
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }
}

enum DRIV3RInstallError: LocalizedError {
    case cannotOpenCabinet
    case invalidArchive
    case tooManyFiles
    case tooLarge
    case unsafePath(String)
    case duplicatePath(String)
    case extractionFailed(String)
    case noGameExecutable
    case noPayload
    case cannotPlace(String)
    case destinationExists

    var errorDescription: String? {
        switch self {
        case .cannotOpenCabinet: return "The disc's InstallShield cabinet could not be opened."
        case .invalidArchive: return "The installer archive is incomplete or invalid."
        case .tooManyFiles: return "The installer contains an unreasonable number of files."
        case .tooLarge: return "The installer contains files that exceed the supported extraction size."
        case .unsafePath(let path): return "The installer contains an unsafe file path: " + path
        case .duplicatePath(let path): return "The installer contains duplicate file paths: " + path
        case .extractionFailed(let name): return "A game file could not be extracted: " + name
        case .noGameExecutable: return "The installer did not contain the DRIV3R game executable."
        case .noPayload: return "The installer did not contain any game data."
        case .cannotPlace(let detail): return "The game files could not be placed in the game drive. " + detail
        case .destinationExists: return "A DRIV3R installation folder already exists. Move or rename it before installing again."
        }
    }
}

enum DRIV3RInstallShield {
    private static let maximumFiles = 100_000
    private static let maximumFileSize = UInt64(UInt32.max)
    private static let maximumTotalSize = UInt64(8) * 1024 * 1024 * 1024

    /// Convert a Windows install path into a safe path below the private extraction directory.
    private static func safeRelativePath(directory: String, filename: String) throws -> String {
        let joined = directory.isEmpty ? filename : directory + "/" + filename
        let normalized = joined.replacingOccurrences(of: "\\", with: "/")
        guard !normalized.isEmpty, normalized.utf8.count <= 1024,
              !normalized.hasPrefix("//"), !normalized.contains("\u{0}"),
              !normalized.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw DRIV3RInstallError.unsafePath(joined)
        }

        var parts = normalized.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        if let first = parts.first, first.count == 2, first.last == ":", first.first?.isLetter == true {
            parts.removeFirst() // C:\... is rooted inside Wine's C: drive, not the iOS filesystem.
        } else if normalized.hasPrefix("/") {
            throw DRIV3RInstallError.unsafePath(joined)
        }

        guard !parts.isEmpty,
              !parts.contains(where: {
                  $0.isEmpty || $0.utf8.count > 255 || $0 == "." || $0 == ".." ||
                  $0.contains(":") ||
                  $0.contains(where: { "<>\"|?*".contains($0) })
              }) else {
            throw DRIV3RInstallError.unsafePath(joined)
        }
        return parts.joined(separator: "/")
    }

    /// Moves the files of `source` into `target`, merging folders (names compared without regard to case). A file
    /// that already exists in `target` is kept (the mod's file wins).
    static func moveMerge(from source: URL, into target: URL) throws {
        let fm = FileManager.default
        var existing: [String: String] = [:]
        for name in (try? fm.contentsOfDirectory(atPath: target.path)) ?? [] { existing[name.lowercased()] = name }
        let items = try fm.contentsOfDirectory(at: source, includingPropertiesForKeys: [.isDirectoryKey], options: [])
        for item in items {
            let name = item.lastPathComponent
            let isFolder = (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            let destination = target.appendingPathComponent(existing[name.lowercased()] ?? name, isDirectory: isFolder)
            if isFolder {
                try fm.createDirectory(at: destination, withIntermediateDirectories: true)
                try moveMerge(from: item, into: destination)
            } else if !fm.fileExists(atPath: destination.path) {
                try fm.moveItem(at: item, to: destination)
            }
        }
    }

    /// `modRoot` (mod-first install): files whose path already exists under that folder (compared without regard to
    /// upper or lower case) are NOT extracted from the disc; the disc-only files are moved into `modRoot` and `modRoot`
    /// is returned. With nil this is the original disc-first install (proven in build 1018/1019).
    static func install(from iso: URL, into drive: URL, mergingInto modRoot: URL? = nil) throws -> URL {
        let fm = FileManager.default
        let workspace = drive.deletingLastPathComponent()
            .appendingPathComponent(".driv3r-install-" + UUID().uuidString, isDirectory: true)
        let cabinets = workspace.appendingPathComponent("cab", isDirectory: true)
        let extracted = workspace.appendingPathComponent("files", isDirectory: true)

        try fm.createDirectory(at: cabinets, withIntermediateDirectories: true)
        try fm.createDirectory(at: extracted, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: workspace) }

        DRIV3RTrace.log("cabinet copy start")
        try DRIV3RDiscCheck.extractCabinetFiles(from: iso, to: cabinets)
        DRIV3RTrace.log("cabinet copy done")
        let cabinetPath = cabinets.appendingPathComponent("data1.cab").path
        guard let unshield = cabinetPath.withCString({ unshield_open($0) }) else {
            throw DRIV3RInstallError.cannotOpenCabinet
        }
        defer { unshield_close(unshield) }

        let fileCount = Int(unshield_file_count(unshield))
        guard fileCount > 0 else { throw DRIV3RInstallError.invalidArchive }
        guard fileCount <= maximumFiles else { throw DRIV3RInstallError.tooManyFiles }

        // Select only the game's own file groups. InstallShield names its installer-support groups with a
        // <Support>, <Engine> or <Disk1> prefix; the game data sits in groups without one ("Default File Group"
        // and the region group, "EUROPE" on the European disc). The per-language <Support> groups repeat file
        // names (_isUser.dll, _isres.dll) and are never part of the game.
        var payloadIndexes = Set<Int>()
        let groupCount = Int(unshield_file_group_count(unshield))
        guard groupCount >= 0, groupCount <= 4096 else { throw DRIV3RInstallError.invalidArchive }
        for groupIndex in 0..<groupCount {
            guard let group = unshield_file_group_get(unshield, Int32(groupIndex)),
                  let rawGroupName = group.pointee.name else { continue }
            let groupName = String(cString: rawGroupName)
            if groupName.hasPrefix("<") { continue }
            let first = Int(group.pointee.first_file)
            let last = Int(group.pointee.last_file)
            if last < first { continue }
            guard first >= 0, last < fileCount else { throw DRIV3RInstallError.invalidArchive }
            payloadIndexes.formUnion(first...last)
        }
        guard !payloadIndexes.isEmpty else { throw DRIV3RInstallError.noPayload }

        var modPaths = Set<String>()
        if let modRoot {
            let base = modRoot.standardizedFileURL.path + "/"
            if let walker = fm.enumerator(at: modRoot.standardizedFileURL, includingPropertiesForKeys: nil, options: []) {
                while let item = walker.nextObject() as? URL {
                    let path = item.standardizedFileURL.path
                    if path.hasPrefix(base) { modPaths.insert(String(path.dropFirst(base.count)).lowercased()) }
                }
            }
        }
        DRIV3RTrace.log("cabinet open, " + String(fileCount) + " records, " + String(payloadIndexes.count) + " payload, " + String(modPaths.count) + " mod paths")
        var seen = Set<String>()
        var total: UInt64 = 0
        var extractedCount = 0
        var executableCandidates: [(score: Int, url: URL)] = []

        for index in 0..<fileCount {
            if Task<Never, Never>.isCancelled { throw CancellationError() }
            guard payloadIndexes.contains(index) else { continue }
            let cIndex = Int32(index)
            guard unshield_file_is_valid(unshield, cIndex) else { continue }

            guard let rawName = unshield_file_name(unshield, cIndex) else {
                throw DRIV3RInstallError.invalidArchive
            }
            let directoryIndex = unshield_file_directory(unshield, cIndex)
            guard directoryIndex >= 0,
                  let rawDirectory = unshield_directory_name(unshield, directoryIndex) else {
                throw DRIV3RInstallError.invalidArchive
            }

            let name = String(cString: rawName)
            let directory = String(cString: rawDirectory)
            let relative = try safeRelativePath(directory: directory, filename: name)
            let folded = relative.lowercased()
            guard seen.insert(folded).inserted else {
                throw DRIV3RInstallError.duplicatePath(relative)
            }
            if modPaths.contains(folded) { continue }   // the Definitive Edition already provides this file

            let size = UInt64(unshield_file_size(unshield, cIndex))
            guard size <= maximumFileSize else { throw DRIV3RInstallError.tooLarge }
            let (nextTotal, overflow) = total.addingReportingOverflow(size)
            guard !overflow, nextTotal <= maximumTotalSize else {
                throw DRIV3RInstallError.tooLarge
            }
            total = nextTotal

            let target = extracted.appendingPathComponent(relative, isDirectory: false)
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)

            if size == 0 {
                guard fm.createFile(atPath: target.path, contents: Data()) else {
                    throw DRIV3RInstallError.extractionFailed(name)
                }
            } else {
                var saved = target.path.withCString { unshield_file_save(unshield, cIndex, $0) }
                if !saved {
                    try? fm.removeItem(at: target)
                    saved = target.path.withCString { unshield_file_save_old(unshield, cIndex, $0) }
                }
                guard saved else { throw DRIV3RInstallError.extractionFailed(name) }
                let values = try target.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                guard values.isRegularFile == true, let actualSize = values.fileSize,
                      actualSize >= 0, UInt64(actualSize) == size else {
                    throw DRIV3RInstallError.extractionFailed(name)
                }
            }
            extractedCount += 1
            if extractedCount % 500 == 0 { DRIV3RTrace.log("extracted " + String(extractedCount) + " files") }

            let lower = name.lowercased()
            if lower.hasPrefix("driv3r"), lower.hasSuffix(".exe") {
                let score = lower == "driv3r.exe" ? 3 : (lower.contains("definitive") ? 4 : 1)
                executableCandidates.append((score, target))
            }
        }
        guard extractedCount > 0 || modRoot != nil else { throw DRIV3RInstallError.noPayload }

        if let modRoot {
            DRIV3RTrace.log("extraction done, " + String(extractedCount) + " disc-only files, merging")
            try moveMerge(from: extracted, into: modRoot)
            return modRoot
        }

        // The retail disc's cabinet does not contain the game program itself. If a driv3r*.exe was extracted it
        // is verified and its folder is the game folder (as before); otherwise the whole extracted game data
        // becomes the game folder, and the program is found later by DRIV3RFinder once it is present in drive_c.
        var gameRoot = extracted.standardizedFileURL
        var gameExecutable: URL?
        if let candidate = executableCandidates.sorted(by: { $0.score > $1.score }).first?.url {
            let handle = try FileHandle(forReadingFrom: candidate)
            let signature = try handle.read(upToCount: 2) ?? Data()
            try? handle.close()
            guard signature.count == 2, signature[0] == 0x4d, signature[1] == 0x5a else {
                throw DRIV3RInstallError.noGameExecutable
            }
            gameExecutable = candidate
            gameRoot = candidate.deletingLastPathComponent().standardizedFileURL
        }

        let rootPath = extracted.standardizedFileURL.path + "/"
        guard gameRoot.path == extracted.standardizedFileURL.path ||
              gameRoot.path.hasPrefix(rootPath) else {
            throw DRIV3RInstallError.unsafePath(gameRoot.path)
        }

        // drive_c does not exist until a Wine prefix has been created, so make sure it is there before moving.
        try fm.createDirectory(at: drive, withIntermediateDirectories: true)

        var destination = drive.appendingPathComponent("DRIV3R", isDirectory: true)
        var suffix = 2
        while fm.fileExists(atPath: destination.path) {
            destination = drive.appendingPathComponent("DRIV3R \(suffix)", isDirectory: true)
            suffix += 1
        }
        do {
            try fm.moveItem(at: gameRoot, to: destination)
        } catch {
            let sourceThere = fm.fileExists(atPath: gameRoot.path)
            let driveThere = fm.fileExists(atPath: drive.path)
            throw DRIV3RInstallError.cannotPlace("(extracted folder exists: \(sourceThere), game drive exists: \(driveThere)) "
                                                 + error.localizedDescription)
        }
        if let executable = gameExecutable {
            return destination.appendingPathComponent(executable.lastPathComponent)
        }
        return destination
    }
}

// MARK: - Definitive Edition download, unpack and mod-first install (handoff v139; NOT compiled or run yet)

enum DRIV3RModError: LocalizedError {
    case noLink
    case downloadFailed(String)
    case wrongFile(String)
    case notEnoughSpace(String)
    case extractFailed(String)

    var errorDescription: String? {
        switch self {
        case .noLink: return "The Definitive Edition download page did not give a download link."
        case .downloadFailed(let detail): return "The Definitive Edition download failed. " + detail
        case .wrongFile(let detail): return "The downloaded file is not the expected Definitive Edition archive. " + detail
        case .notEnoughSpace(let detail): return "Not enough free storage. " + detail
        case .extractFailed(let detail): return "The Definitive Edition files could not be unpacked. " + detail
        }
    }
}

/// Downloads the mod archive (one user-started download, honest app agent, resumable, fresh link when one expires),
/// checks it, and unpacks only the "Definitive Edition" folder.
enum DRIV3RMod {
    static let startPage = "https://www.moddb.com/downloads/start/284307"
    static let archiveSize: Int64 = 2_674_630_779
    static let archiveMD5 = "a407dd6606165a7c8ae106cf1448624a"      // read from a screenshot (v118): verify against the page
    static let unpackedSize: Int64 = 4_303_626_047                   // bytes under the prefix (7-Zip listing, v124)
    static let prefix = "Driv3r Definitive Edition Mod/Definitive Edition/"
    static let agent = "Madeira/1 CFNetwork/1568 Darwin/24.0"
    private static let chunk: Int64 = 32 * 1024 * 1024
    private static let session = URLSession(configuration: .default)

    static func gb(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }

    static func freeBytes(at url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? Int64.max
    }

    private static func request(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url)
        r.setValue(agent, forHTTPHeaderField: "User-Agent")
        r.timeoutInterval = 60
        return r
    }

    /// Reads the mirror link from the start page and follows it to the signed file address (valid about 15 minutes).
    static func freshLink() async throws -> URL {
        guard let start = URL(string: startPage) else { throw DRIV3RModError.noLink }
        let (data, response) = try await session.data(for: request(start))
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw DRIV3RModError.downloadFailed("The download page answered with an error.")
        }
        let html = String(decoding: data, as: UTF8.self)
        guard let found = html.range(of: #"/downloads/mirror/[0-9]+/[0-9]+/[0-9a-f]+"#, options: .regularExpression),
              let mirror = URL(string: "https://www.moddb.com" + String(html[found])) else { throw DRIV3RModError.noLink }
        var probe = request(mirror)
        probe.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        let (_, answer) = try await session.data(for: probe)
        guard let reply = answer as? HTTPURLResponse, reply.statusCode == 206, let final = reply.url,
              final.host != "www.moddb.com" else {
            throw DRIV3RModError.downloadFailed("The download address could not be resolved.")
        }
        let range = reply.value(forHTTPHeaderField: "Content-Range") ?? ""
        guard range.hasSuffix("/" + String(archiveSize)) else {
            throw DRIV3RModError.wrongFile("The download is not the expected size.")
        }
        return final
    }

    private static func append(_ piece: URL, to part: URL, at offset: Int64) throws {
        let input = try FileHandle(forReadingFrom: piece)
        defer { try? input.close() }
        let output = try FileHandle(forWritingTo: part)
        defer { try? output.close() }
        try output.truncate(atOffset: UInt64(offset))
        try output.seek(toOffset: UInt64(offset))
        var finished = false
        while !finished {
            try autoreleasepool {
                guard let data = try input.read(upToCount: 8 * 1024 * 1024), !data.isEmpty else { finished = true; return }
                try output.write(contentsOf: data)
            }
        }
    }

    static func fileSize(_ url: URL) -> Int64 {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? NSNumber
        return size?.int64Value ?? 0
    }

    /// Resumable: continues from the size of `part`. Gets a fresh link after any failure.
    static func download(to part: URL, report: @Sendable (String) -> Void) async throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: part.path) { _ = fm.createFile(atPath: part.path, contents: nil) }
        var have = fileSize(part)
        if have > archiveSize {
            try fm.removeItem(at: part)
            _ = fm.createFile(atPath: part.path, contents: nil)
            have = 0
        }
        var link: URL?
        var failures = 0
        while have < archiveSize {
            try Task.checkCancellation()
            do {
                if link == nil { link = try await freshLink() }
                guard let address = link else { throw DRIV3RModError.noLink }
                let end = min(have + chunk, archiveSize) - 1
                var req = request(address)
                req.setValue("bytes=\(have)-\(end)", forHTTPHeaderField: "Range")
                req.timeoutInterval = 120
                let (temporary, response) = try await session.download(for: req)
                defer { try? fm.removeItem(at: temporary) }
                guard let http = response as? HTTPURLResponse, http.statusCode == 206,
                      fileSize(temporary) == end - have + 1 else {
                    link = nil
                    throw DRIV3RModError.downloadFailed("The server sent an unexpected answer.")
                }
                try append(temporary, to: part, at: have)
                have = end + 1
                failures = 0
                report("Downloading the Definitive Edition: " + gb(have) + " of " + gb(archiveSize))
            } catch {
                if Task.isCancelled || error is CancellationError { throw CancellationError() }
                failures += 1
                link = nil
                if failures >= 6 {
                    if let known = error as? DRIV3RModError { throw known }
                    throw DRIV3RModError.downloadFailed(error.localizedDescription)
                }
                try await Task.sleep(nanoseconds: UInt64(failures) * 2_000_000_000)
            }
        }
    }

    static func md5Hex(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = Insecure.MD5()
        var finished = false
        while !finished {
            try autoreleasepool {
                guard let data = try handle.read(upToCount: 4 * 1024 * 1024), !data.isEmpty else { finished = true; return }
                hasher.update(data: data)
            }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private final class Ticker {
        let report: @Sendable (String) -> Void
        var last = Date.distantPast
        init(_ report: @escaping @Sendable (String) -> Void) { self.report = report }
        func tick(_ files: Int64, _ bytes: Int64) {
            let now = Date()
            guard now.timeIntervalSince(last) >= 1 else { return }
            last = now
            report("Unpacking the Definitive Edition: " + DRIV3RMod.gb(bytes) + " of " + DRIV3RMod.gb(DRIV3RMod.unpackedSize))
        }
    }

    /// Unpacks only the "Definitive Edition" folder of the archive into `destination` (streams; never loads a block).
    static func unpack(_ archive: URL, to destination: URL, report: @escaping @Sendable (String) -> Void) throws {
        let ticker = Ticker(report)
        var result = d3r7z_result()
        let code = d3r7z_extract(archive.path, prefix, destination.path, { context, files, bytes, _ in
            guard let context else { return 0 }
            Unmanaged<Ticker>.fromOpaque(context).takeUnretainedValue().tick(files, bytes)
            return Task.isCancelled ? 1 : 0
        }, Unmanaged.passUnretained(ticker).toOpaque(), &result)
        if code == 2 { throw CancellationError() }
        if code != 0 {
            let message = withUnsafeBytes(of: &result.error) { raw in
                String(cString: raw.bindMemory(to: CChar.self).baseAddress!)
            }
            throw DRIV3RModError.extractFailed(message)
        }
    }
}

/// The whole install: download and unpack the Definitive Edition first, then add only the disc files it does not have.
enum DRIV3RModFirst {
    static func install(from iso: URL, into drive: URL, report: @escaping @Sendable (String) -> Void) async throws -> URL {
        let fm = FileManager.default
        let game = drive.appendingPathComponent("DRIV3R", isDirectory: true)
        guard !fm.fileExists(atPath: game.path) else { throw DRIV3RInstallError.destinationExists }

        let parent = drive.deletingLastPathComponent()
        let downloads = parent.appendingPathComponent(".driv3r-mod", isDirectory: true)
        let part = downloads.appendingPathComponent("mod.7z.part")
        let work = parent.appendingPathComponent(".driv3r-install-" + UUID().uuidString, isDirectory: true)
        let staged = work.appendingPathComponent("game", isDirectory: true)
        try fm.createDirectory(at: downloads, withIntermediateDirectories: true)
        try fm.createDirectory(at: staged, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }

        let alreadyThere = min(DRIV3RMod.fileSize(part), DRIV3RMod.archiveSize)
        let need = (DRIV3RMod.archiveSize - alreadyThere) + DRIV3RMod.unpackedSize + 500 * 1024 * 1024
        let free = DRIV3RMod.freeBytes(at: parent)
        guard free >= need else {
            throw DRIV3RModError.notEnoughSpace("The download and unpacking need about " + DRIV3RMod.gb(need) + " free; " + DRIV3RMod.gb(free) + " is free.")
        }

        DRIV3RTrace.log("install start")
        try await DRIV3RMod.download(to: part, report: report)
        DRIV3RTrace.log("download done")
        guard DRIV3RMod.fileSize(part) == DRIV3RMod.archiveSize else {
            throw DRIV3RModError.wrongFile("The size does not match.")
        }
        report("Checking the download")
        guard try DRIV3RMod.md5Hex(of: part) == DRIV3RMod.archiveMD5 else {
            try? fm.removeItem(at: part)
            throw DRIV3RModError.wrongFile("The checksum does not match. Try again.")
        }

        DRIV3RTrace.log("md5 ok")
        try DRIV3RMod.unpack(part, to: staged, report: report)
        DRIV3RTrace.log("unpack done")
        try? fm.removeItem(at: downloads)      // the archive is no longer needed: frees 2.7 GB before the disc step

        let discNeed = Int64(3_700_000_000) + Int64(5_100_000_000)
        let free2 = DRIV3RMod.freeBytes(at: parent)
        guard free2 >= discNeed else {
            throw DRIV3RModError.notEnoughSpace("Adding the disc files needs about " + DRIV3RMod.gb(discNeed) + " free; " + DRIV3RMod.gb(free2) + " is free.")
        }
        report("Adding the game files from the disc. This can take several minutes.")
        DRIV3RTrace.log("disc step start, free " + DRIV3RMod.gb(free2))
        _ = try DRIV3RInstallShield.install(from: iso, into: drive, mergingInto: staged)
        DRIV3RTrace.log("disc step done")

        try fm.createDirectory(at: drive, withIntermediateDirectories: true)
        do {
            try fm.moveItem(at: staged, to: game)
        } catch {
            throw DRIV3RInstallError.cannotPlace(error.localizedDescription)
        }
        DRIV3RTrace.log("moved to drive_c/DRIV3R, install complete")
        return game
    }
}
