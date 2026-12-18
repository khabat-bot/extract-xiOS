import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct ConversionOutcome: Sendable {
    let shareURL: URL
    let jobDirectory: URL
    let completionMessage: String
}

enum ConversionError: LocalizedError {
    case unsupportedFile
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedFile:
            return "Choose an .iso file or a folder with game files."
        case .failed(let message):
            return message
        }
    }
}

enum ConversionEngine {
    static func convert(inputURL: URL) throws -> ConversionOutcome {
        let fileManager = FileManager.default
        let jobDirectory = fileManager.temporaryDirectory
            .appendingPathComponent("xiOS-\(UUID().uuidString)", isDirectory: true)

        try fileManager.createDirectory(at: jobDirectory, withIntermediateDirectories: true)

        do {
            let values = try inputURL.resourceValues(forKeys: [.isDirectoryKey])
            let isDirectory = values.isDirectory ?? inputURL.hasDirectoryPath

            if isDirectory {
                return try buildISO(from: inputURL, in: jobDirectory, fileManager: fileManager)
            }

            guard inputURL.pathExtension.lowercased() == "iso" else {
                throw ConversionError.unsupportedFile
            }
            return try extractISO(from: inputURL, in: jobDirectory, fileManager: fileManager)
        } catch {
            try? fileManager.removeItem(at: jobDirectory)
            throw error
        }
    }

    private static func buildISO(
        from inputURL: URL,
        in jobDirectory: URL,
        fileManager: FileManager
    ) throws -> ConversionOutcome {
        let folderName = safeName(inputURL.lastPathComponent, fallback: "Game")
        let outputDirectory = jobDirectory.appendingPathComponent("ISO", isDirectory: true)
        try fileManager.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        let isoName = "\(folderName).iso"
        var errorBuffer = [CChar](repeating: 0, count: 4096)

        let status = inputURL.path.withCString { inputPointer in
            outputDirectory.path.withCString { outputPointer in
                isoName.withCString { namePointer in
                    errorBuffer.withUnsafeMutableBufferPointer { errorPointer in
                        xios_create_iso(
                            inputPointer,
                            outputPointer,
                            namePointer,
                            errorPointer.baseAddress,
                            errorPointer.count
                        )
                    }
                }
            }
        }

        if status != 0 {
            throw ConversionError.failed(errorMessage(from: errorBuffer, fallback: "Could not build the ISO."))
        }

        let isoURL = outputDirectory.appendingPathComponent(isoName)
        guard fileManager.fileExists(atPath: isoURL.path) else {
            throw ConversionError.failed("The ISO file was not created.")
        }

        return ConversionOutcome(
            shareURL: isoURL,
            jobDirectory: jobDirectory,
            completionMessage: "ISO file created."
        )
    }

    private static func extractISO(
        from inputURL: URL,
        in jobDirectory: URL,
        fileManager: FileManager
    ) throws -> ConversionOutcome {
        let baseName = safeName(inputURL.deletingPathExtension().lastPathComponent, fallback: "Game")
        let extractedParent = jobDirectory.appendingPathComponent("Extracted", isDirectory: true)
        let extractedDirectory = extractedParent.appendingPathComponent(baseName, isDirectory: true)
        try fileManager.createDirectory(at: extractedDirectory, withIntermediateDirectories: true)

        var errorBuffer = [CChar](repeating: 0, count: 4096)

        let status = inputURL.path.withCString { inputPointer in
            extractedDirectory.path.withCString { outputPointer in
                errorBuffer.withUnsafeMutableBufferPointer { errorPointer in
                    xios_extract_iso(
                        inputPointer,
                        outputPointer,
                        errorPointer.baseAddress,
                        errorPointer.count
                    )
                }
            }
        }

        if status != 0 {
            throw ConversionError.failed(errorMessage(from: errorBuffer, fallback: "Could not extract the ISO."))
        }

        let zipURL = jobDirectory.appendingPathComponent("\(baseName).zip")
        try zipItem(at: extractedDirectory, to: zipURL)

        return ConversionOutcome(
            shareURL: zipURL,
            jobDirectory: jobDirectory,
            completionMessage: "Extracted game files are ready as a ZIP archive."
        )
    }

    private static func errorMessage(from buffer: [CChar], fallback: String) -> String {
        let message = String(cString: buffer).trimmingCharacters(in: .whitespacesAndNewlines)
        return message.isEmpty ? fallback : message
    }

    private static func safeName(_ raw: String, fallback: String) -> String {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")

        let base = cleaned.isEmpty || cleaned == "." || cleaned == ".." ? fallback : cleaned
        var result = ""

        for character in base {
            if result.utf8.count + String(character).utf8.count > 100 {
                break
            }
            result.append(character)
        }

        return result.isEmpty ? fallback : result
    }

    private static func zipItem(at sourceURL: URL, to destinationURL: URL) throws {
        let coordinator = NSFileCoordinator()
        var coordinationError: NSError?
        var copyError: Error?
        var copied = false

        coordinator.coordinate(
            readingItemAt: sourceURL,
            options: .forUploading,
            error: &coordinationError
        ) { temporaryZipURL in
            do {
                let fileManager = FileManager.default
                if fileManager.fileExists(atPath: destinationURL.path) {
                    try fileManager.removeItem(at: destinationURL)
                }
                do {
                    try fileManager.moveItem(at: temporaryZipURL, to: destinationURL)
                } catch {
                    try fileManager.copyItem(at: temporaryZipURL, to: destinationURL)
                }
                copied = true
            } catch {
                copyError = error
            }
        }

        if let coordinationError {
            throw coordinationError
        }
        if let copyError {
            throw copyError
        }
        guard copied else {
            throw ConversionError.failed("Could not create the ZIP archive.")
        }
    }
}

struct SharePayload: Identifiable {
    let id = UUID()
    let shareURL: URL
    let jobDirectory: URL
    let completionMessage: String
}

@MainActor
final class ConversionModel: ObservableObject {
    @Published var isImporterPresented = false
    @Published var isWorking = false
    @Published var workingTitle = ""
    @Published var errorMessage: String?
    @Published var completionMessage: String?
    @Published var sharePayload: SharePayload?

    private var pendingShare: SharePayload?

    var isBusy: Bool {
        isWorking || sharePayload != nil || pendingShare != nil
    }

    func chooseInput() {
        guard !isBusy else { return }
        errorMessage = nil
        completionMessage = nil
        isImporterPresented = true
    }

    func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let inputURL = urls.first else { return }
            beginConversion(inputURL: inputURL)
        case .failure(let error):
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError {
                return
            }
            errorMessage = error.localizedDescription
        }
    }

    private func beginConversion(inputURL: URL) {
        guard !isBusy else { return }

        errorMessage = nil
        completionMessage = nil
        workingTitle = inputURL.lastPathComponent.isEmpty ? "Selected item" : inputURL.lastPathComponent
        isWorking = true

        Task.detached(priority: .userInitiated) { [weak self] in
            let didAccess = inputURL.startAccessingSecurityScopedResource()
            defer {
                if didAccess {
                    inputURL.stopAccessingSecurityScopedResource()
                }
            }

            do {
                let outcome = try ConversionEngine.convert(inputURL: inputURL)
                await MainActor.run {
                    self?.finishConversion(outcome)
                }
            } catch {
                await MainActor.run {
                    self?.failConversion(error)
                }
            }
        }
    }

    private func finishConversion(_ outcome: ConversionOutcome) {
        isWorking = false
        let payload = SharePayload(
            shareURL: outcome.shareURL,
            jobDirectory: outcome.jobDirectory,
            completionMessage: outcome.completionMessage
        )
        pendingShare = payload
        sharePayload = payload
    }

    private func failConversion(_ error: Error) {
        isWorking = false
        errorMessage = error.localizedDescription
    }

    /// Called by the share sheet when the user finishes or cancels.
    func shareFinished() {
        sharePayload = nil

        guard let pending = pendingShare else { return }
        pendingShare = nil

        try? FileManager.default.removeItem(at: pending.jobDirectory)
        completionMessage = pending.completionMessage
    }

    /// Called when SwiftUI dismisses the share sheet.
    func shareSheetDismissed() {
        shareFinished()
    }
}
