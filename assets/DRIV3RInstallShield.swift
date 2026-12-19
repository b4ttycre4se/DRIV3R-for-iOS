// SPDX-License-Identifier: GPL-3.0-only
// DRIV3R InstallShield extraction bridge. The installer executable is never run.

import Foundation

enum DRIV3RInstallError: LocalizedError {
    case cannotOpenCabinet
    case invalidArchive
    case tooManyFiles
    case tooLarge
    case unsafePath(String)
    case duplicatePath(String)
    case extractionFailed(String)
    case noGameExecutable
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

    static func install(from iso: URL, into drive: URL) throws -> URL {
        let fm = FileManager.default
        let workspace = drive.deletingLastPathComponent()
            .appendingPathComponent(".driv3r-install-" + UUID().uuidString, isDirectory: true)
        let cabinets = workspace.appendingPathComponent("cab", isDirectory: true)
        let extracted = workspace.appendingPathComponent("files", isDirectory: true)

        try fm.createDirectory(at: cabinets, withIntermediateDirectories: true)
        try fm.createDirectory(at: extracted, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: workspace) }

        try DRIV3RDiscCheck.extractCabinetFiles(from: iso, to: cabinets)
        let cabinetPath = cabinets.appendingPathComponent("data1.cab").path
        guard let unshield = cabinetPath.withCString({ unshield_open($0) }) else {
            throw DRIV3RInstallError.cannotOpenCabinet
        }
        defer { unshield_close(unshield) }

        let fileCount = Int(unshield_file_count(unshield))
        guard fileCount > 0 else { throw DRIV3RInstallError.invalidArchive }
        guard fileCount <= maximumFiles else { throw DRIV3RInstallError.tooManyFiles }

        var seen = Set<String>()
        var total: UInt64 = 0
        var executableCandidates: [(score: Int, url: URL)] = []

        for index in 0..<fileCount {
            if Task<Never, Never>.isCancelled { throw CancellationError() }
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

            let lower = name.lowercased()
            if lower.hasPrefix("driv3r"), lower.hasSuffix(".exe") {
                let score = lower == "driv3r.exe" ? 3 : (lower.contains("definitive") ? 4 : 1)
                executableCandidates.append((score, target))
            }
        }

        guard let gameExecutable = executableCandidates.sorted(by: { $0.score > $1.score }).first?.url else {
            throw DRIV3RInstallError.noGameExecutable
        }
        let handle = try FileHandle(forReadingFrom: gameExecutable)
        let signature = try handle.read(upToCount: 2) ?? Data()
        try? handle.close()
        guard signature.count == 2, signature[0] == 0x4d, signature[1] == 0x5a else {
            throw DRIV3RInstallError.noGameExecutable
        }

        let rootPath = extracted.standardizedFileURL.path + "/"
        let gameRoot = gameExecutable.deletingLastPathComponent().standardizedFileURL
        guard gameRoot.path == extracted.standardizedFileURL.path ||
              gameRoot.path.hasPrefix(rootPath) else {
            throw DRIV3RInstallError.unsafePath(gameRoot.path)
        }

        var destination = drive.appendingPathComponent("DRIV3R", isDirectory: true)
        var suffix = 2
        while fm.fileExists(atPath: destination.path) {
            destination = drive.appendingPathComponent("DRIV3R \(suffix)", isDirectory: true)
            suffix += 1
        }
        try fm.moveItem(at: gameRoot, to: destination)
        return destination.appendingPathComponent(gameExecutable.lastPathComponent)
    }
}
