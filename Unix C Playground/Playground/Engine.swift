//
//  Engine.swift
//  Unix C Playground
//
//  Swift wrapper around the C engine: prepares the sandbox disk, runs
//  programs on a background queue and streams their output back.
//

import Foundation

struct PlaygroundResult {
    var exitValue: Int32
    var timedOut: Bool
    var setupError: String?
}

enum SourceImportError: LocalizedError {
    case unsupportedFileType
    case invalidEncoding

    var errorDescription: String? {
        switch self {
        case .unsupportedFileType:
            return "Choose a .c or .txt file."
        case .invalidEncoding:
            return "The selected file is not valid UTF-8 text."
        }
    }
}

final class PlaygroundEngine {
    static let shared = PlaygroundEngine()

    /// The sandbox disk: the working directory every program starts in.
    let vfsURL: URL = {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("vfs", isDirectory: true)
    }()

    /// Files a fresh sandbox starts with, so file programs have something to chew on.
    private let seedFiles: [(name: String, content: String)] = [
        ("notes.txt", "Groceries:\n- eggs\n- coffee\n- paper towels\n"),
        ("numbers.txt", "3\n1\n4\n1\n5\n9\n2\n6\n"),
        ("greeting.txt", "hello from the sandbox\n"),
    ]

    func prepare() {
        let sandboxAlreadyExists = FileManager.default.fileExists(atPath: vfsURL.path)
        try? FileManager.default.createDirectory(at: vfsURL, withIntermediateDirectories: true)

        guard !sandboxAlreadyExists else { return }

        for seed in seedFiles {
            let url = vfsURL.appendingPathComponent(seed.name)
            try? seed.content.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    func resetSandbox() {
        try? FileManager.default.removeItem(at: vfsURL)
        prepare()
    }

    struct SandboxFile: Identifiable {
        let name: String
        let size: Int
        var id: String { name }
    }

    func sandboxFiles() -> [SandboxFile] {
        prepare()

        let contents = (try? FileManager.default.contentsOfDirectory(atPath: vfsURL.path)) ?? []

        return contents
            .filter { !$0.hasPrefix(".") }
            .compactMap { name -> SandboxFile? in
                let url = vfsURL.appendingPathComponent(name)
                guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
                      attributes[.type] as? FileAttributeType == .typeRegular else {
                    return nil
                }
                let size = (attributes[.size] as? Int) ?? 0
                return SandboxFile(name: name, size: size)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func readSandboxFile(named name: String) -> String? {
        prepare()
        guard let url = sandboxFileURL(named: name), isRegularFile(at: url) else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    func writeSandboxFile(named name: String, contents: String) -> Bool {
        prepare()
        guard let url = sandboxFileURL(named: name), isRegularFile(at: url) else { return false }
        do {
            try contents.write(to: url, atomically: true, encoding: .utf8)
            return true
        } catch {
            return false
        }
    }

    func createSandboxFile(named name: String, contents: String = "") -> Bool {
        prepare()
        guard let url = sandboxFileURL(named: name),
              ["c", "txt"].contains(url.pathExtension.lowercased()),
              !FileManager.default.fileExists(atPath: url.path) else {
            return false
        }
        do {
            try contents.write(to: url, atomically: true, encoding: .utf8)
            return true
        } catch {
            return false
        }
    }

    func renameSandboxFile(named name: String, to newName: String) -> Bool {
        prepare()
        guard let source = sandboxFileURL(named: name),
              let destination = sandboxFileURL(named: newName),
              isRegularFile(at: source),
              !FileManager.default.fileExists(atPath: destination.path) else {
            return false
        }
        do {
            try FileManager.default.moveItem(at: source, to: destination)
            return true
        } catch {
            return false
        }
    }

    func deleteSandboxFile(named name: String) -> Bool {
        prepare()
        guard let url = sandboxFileURL(named: name), isRegularFile(at: url) else { return false }
        do {
            try FileManager.default.removeItem(at: url)
            return true
        } catch {
            return false
        }
    }

    private func sandboxFileURL(named name: String) -> URL? {
        guard !name.isEmpty,
              name != ".",
              name != "..",
              !name.contains("/"),
              !name.contains("\\") else {
            return nil
        }
        return vfsURL.appendingPathComponent(name, isDirectory: false)
    }

    private func isRegularFile(at url: URL) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else { return false }
        return attributes[.type] as? FileAttributeType == .typeRegular
    }

    func importSourceFile(from sourceURL: URL) throws -> (name: String, source: String) {
        let fileName = sourceURL.lastPathComponent
        let fileExtension = sourceURL.pathExtension.lowercased()
        guard fileExtension == "c" || fileExtension == "txt" else {
            throw SourceImportError.unsupportedFileType
        }

        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let data = try Data(contentsOf: sourceURL)
        guard let source = String(data: data, encoding: .utf8) else {
            throw SourceImportError.invalidEncoding
        }

        prepare()
        try data.write(to: vfsURL.appendingPathComponent(fileName), options: .atomic)
        return (fileName, source)
    }

    /// Runs a program. `onChunk` is called on the main thread with output as
    /// it arrives; `onDone` is called on the main thread when the run ends.
    func run(source: String,
             stdin: String,
             timeout: Int32 = 10,
             onChunk: @escaping (String) -> Void,
             onDone: @escaping (PlaygroundResult) -> Void) {
        prepare()

        let sink = OutputSink()
        sink.onChunk = onChunk
        let context = Unmanaged.passRetained(sink).toOpaque()
        let vfsPath = vfsURL.path

        DispatchQueue.global(qos: .userInitiated).async {
            let outputFn: @convention(c) (UnsafePointer<CChar>?, UnsafeMutableRawPointer?) -> Void = { chunk, context in
                guard let chunk = chunk, let context = context else { return }
                let sink = Unmanaged<OutputSink>.fromOpaque(context).takeUnretainedValue()
                sink.push(String(utf8String: chunk) ?? "")
            }

            var exitValue: Int32 = -1
            var timedOut: Int32 = 0
            var errorBuffer = [CChar](repeating: 0, count: 512)

            let resultCode = PlaygroundRunProgram(vfsPath,
                                                  source,
                                                  stdin,
                                                  timeout,
                                                  outputFn,
                                                  context,
                                                  &exitValue,
                                                  &timedOut,
                                                  &errorBuffer,
                                                  Int32(errorBuffer.count))

            Unmanaged<OutputSink>.fromOpaque(context).release()

            let setupError = resultCode != 0
                ? (String(utf8String: errorBuffer) ?? "the engine could not start the program")
                : nil

            let result = PlaygroundResult(exitValue: exitValue,
                                          timedOut: timedOut != 0,
                                          setupError: setupError)

            DispatchQueue.main.async {
                onDone(result)
            }
        }
    }

    func stop() {
        PlaygroundStopProgram()
    }
}

/// Collects program output on the engine thread and forwards it to the main thread.
private final class OutputSink {
    var onChunk: ((String) -> Void)?

    private var collectedOutput = ""
    private let lock = NSLock()

    func push(_ text: String) {
        lock.lock()
        collectedOutput += text
        lock.unlock()

        DispatchQueue.main.async { [onChunk] in
            onChunk?(text)
        }
    }
}
