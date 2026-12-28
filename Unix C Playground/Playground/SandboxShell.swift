//
//  SandboxShell.swift
//  Unix C Playground
//
//  Small shell REPL sharing the C interpreter's Documents/vfs directory.
//

import Foundation

enum LCARSConsoleMode: Equatable {
    case c
    case shell
}

struct SandboxShell {
    private let rootURL: URL
    private(set) var workingDirectory: [String] = []

    init(rootURL: URL = PlaygroundEngine.shared.vfsURL) {
        self.rootURL = rootURL
    }

    var prompt: String {
        workingDirectory.isEmpty ? "/" : "/" + workingDirectory.joined(separator: "/")
    }

    mutating func execute(_ line: String) -> String {
        PlaygroundEngine.shared.prepare()

        let arguments: [String]
        do {
            arguments = try Self.tokenize(line)
        } catch {
            return "sh: unmatched quote\n"
        }

        guard let command = arguments.first else { return "" }
        let operands = Array(arguments.dropFirst())

        switch command {
        case "pwd":
            return operands.isEmpty ? "\(prompt)\n" : "pwd: too many arguments\n"
        case "cd":
            return changeDirectory(operands)
        case "echo":
            return operands.joined(separator: " ") + "\n"
        case "ls":
            return listFiles(operands)
        case "cat":
            return concatenate(operands)
        case "rm":
            return removeFiles(operands)
        case "cp":
            return copyFile(operands)
        case "mv":
            return moveFile(operands)
        case "head":
            return showLines(operands, fromEnd: false)
        case "tail":
            return showLines(operands, fromEnd: true)
        case "wc":
            return countWords(operands)
        default:
            return "sh: \(command): command not found\n"
        }
    }

    private mutating func changeDirectory(_ operands: [String]) -> String {
        guard operands.count <= 1 else { return "cd: too many arguments\n" }
        let targetPath = operands.first ?? "/"
        guard let target = url(for: targetPath) else { return "cd: \(targetPath): outside sandbox\n" }

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: target.path, isDirectory: &isDirectory) else {
            return "cd: \(targetPath): No such file or directory\n"
        }
        guard isDirectory.boolValue else { return "cd: \(targetPath): Not a directory\n" }

        workingDirectory = pathComponents(for: targetPath)
        return ""
    }

    private func listFiles(_ operands: [String]) -> String {
        var longFormat = false
        var paths: [String] = []
        for operand in operands {
            if operand == "-l" {
                longFormat = true
            } else {
                paths.append(operand)
            }
        }
        if paths.isEmpty { paths = ["."] }

        var output = ""
        for path in paths {
            guard let target = url(for: path) else {
                output += "ls: \(path): outside sandbox\n"
                continue
            }
            guard FileManager.default.fileExists(atPath: target.path) else {
                output += "ls: \(path): No such file or directory\n"
                continue
            }

            var isDirectory: ObjCBool = false
            FileManager.default.fileExists(atPath: target.path, isDirectory: &isDirectory)
            if isDirectory.boolValue {
                let names = ((try? FileManager.default.contentsOfDirectory(atPath: target.path)) ?? [])
                    .filter { !$0.hasPrefix(".") }
                    .sorted()
                if paths.count > 1 { output += "\(path):\n" }
                for name in names {
                    let child = target.appendingPathComponent(name)
                    output += longFormat ? longListing(child, name: name) : name + "\n"
                }
            } else {
                output += longFormat ? longListing(target, name: target.lastPathComponent) : target.lastPathComponent + "\n"
            }
        }
        return output
    }

    private func concatenate(_ operands: [String]) -> String {
        guard !operands.isEmpty else { return "cat: missing file operand\n" }
        var output = ""
        for path in operands {
            guard let target = url(for: path) else {
                output += "cat: \(path): outside sandbox\n"
                continue
            }
            do {
                let data = try Data(contentsOf: target)
                guard let text = String(data: data, encoding: .utf8) else {
                    output += "cat: \(path): file is not UTF-8 text\n"
                    continue
                }
                output += text
            } catch {
                output += "cat: \(path): No such file or directory\n"
            }
        }
        return output
    }

    private func removeFiles(_ operands: [String]) -> String {
        guard !operands.isEmpty else { return "rm: missing file operand\n" }
        var output = ""
        for path in operands {
            guard let target = url(for: path) else {
                output += "rm: \(path): outside sandbox\n"
                continue
            }
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: target.path, isDirectory: &isDirectory) else {
                output += "rm: \(path): No such file or directory\n"
                continue
            }
            if isDirectory.boolValue {
                output += "rm: \(path): is a directory\n"
                continue
            }
            do {
                try FileManager.default.removeItem(at: target)
            } catch {
                output += "rm: \(path): \(error.localizedDescription)\n"
            }
        }
        return output
    }

    private func copyFile(_ operands: [String]) -> String {
        guard operands.count == 2 else { return "cp: usage: cp source destination\n" }
        let sourcePath = operands[0]
        let destinationPath = operands[1]
        guard let source = url(for: sourcePath), let destination = url(for: destinationPath) else {
            return "cp: path outside sandbox\n"
        }
        var sourceIsDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: source.path, isDirectory: &sourceIsDirectory) else {
            return "cp: \(sourcePath): No such file or directory\n"
        }
        guard !sourceIsDirectory.boolValue else { return "cp: \(sourcePath): is a directory\n" }

        let finalDestination = destinationURL(destination, sourceName: source.lastPathComponent)
        if source.standardizedFileURL == finalDestination.standardizedFileURL {
            return "cp: \(sourcePath) and \(destinationPath) are the same file\n"
        }
        do {
            let data = try Data(contentsOf: source)
            try data.write(to: finalDestination, options: .atomic)
            return ""
        } catch {
            return "cp: \(destinationPath): \(error.localizedDescription)\n"
        }
    }

    private func moveFile(_ operands: [String]) -> String {
        guard operands.count == 2 else { return "mv: usage: mv source destination\n" }
        let sourcePath = operands[0]
        let destinationPath = operands[1]
        guard let source = url(for: sourcePath), let destination = url(for: destinationPath) else {
            return "mv: path outside sandbox\n"
        }
        guard FileManager.default.fileExists(atPath: source.path) else {
            return "mv: \(sourcePath): No such file or directory\n"
        }

        let finalDestination = destinationURL(destination, sourceName: source.lastPathComponent)
        if source.standardizedFileURL == finalDestination.standardizedFileURL {
            return "mv: \(sourcePath) and \(destinationPath) are the same file\n"
        }
        do {
            if FileManager.default.fileExists(atPath: finalDestination.path) {
                try FileManager.default.removeItem(at: finalDestination)
            }
            try FileManager.default.moveItem(at: source, to: finalDestination)
            return ""
        } catch {
            return "mv: \(destinationPath): \(error.localizedDescription)\n"
        }
    }

    private func showLines(_ operands: [String], fromEnd: Bool) -> String {
        var count = 10
        var paths = operands
        if paths.count >= 2, paths[0] == "-n" {
            guard let requested = Int(paths[1]), requested >= 0 else {
                return "\(fromEnd ? "tail" : "head"): invalid line count\n"
            }
            count = requested
            paths.removeFirst(2)
        } else if paths.count >= 2, paths[0].hasPrefix("-") {
            let number = String(paths[0].dropFirst())
            if let requested = Int(number), requested >= 0 {
                count = requested
                paths.removeFirst()
            }
        }
        guard !paths.isEmpty else { return "\(fromEnd ? "tail" : "head"): missing file operand\n" }

        var output = ""
        for path in paths {
            guard let target = url(for: path), let data = try? Data(contentsOf: target),
                  let text = String(data: data, encoding: .utf8) else {
                output += "\(fromEnd ? "tail" : "head"): \(path): cannot read file\n"
                continue
            }
            var lines = text.components(separatedBy: "\n")
            let endsInNewline = text.hasSuffix("\n")
            if endsInNewline { lines.removeLast() }
            let selected = fromEnd ? Array(lines.suffix(count)) : Array(lines.prefix(count))
            if !selected.isEmpty {
                output += selected.joined(separator: "\n")
                if endsInNewline || selected.count < lines.count { output += "\n" }
            }
        }
        return output
    }

    private func countWords(_ operands: [String]) -> String {
        guard !operands.isEmpty else { return "wc: missing file operand\n" }
        var output = ""
        var totals = (lines: 0, words: 0, bytes: 0)
        for path in operands {
            guard let target = url(for: path), let data = try? Data(contentsOf: target),
                  let text = String(data: data, encoding: .utf8) else {
                output += "wc: \(path): cannot read file\n"
                continue
            }
            let lines = text.reduce(into: 0) { if $1 == "\n" { $0 += 1 } }
            let words = text.split(whereSeparator: { $0.isWhitespace }).count
            let bytes = data.count
            totals.lines += lines
            totals.words += words
            totals.bytes += bytes
            output += Self.wcLine(lines: lines, words: words, bytes: bytes, name: path)
        }
        if operands.count > 1 {
            output += Self.wcLine(lines: totals.lines, words: totals.words, bytes: totals.bytes, name: "total")
        }
        return output
    }

    private func longListing(_ url: URL, name: String) -> String {
        let attributes = (try? FileManager.default.attributesOfItem(atPath: url.path)) ?? [:]
        let isDirectory = attributes[.type] as? FileAttributeType == .typeDirectory
        let permissions = (attributes[.posixPermissions] as? NSNumber)?.intValue ?? 0
        let size = (attributes[.size] as? NSNumber)?.intValue ?? 0
        var mode = isDirectory ? "d" : "-"
        let symbols: [(Int, Character)] = [(0o400, "r"), (0o200, "w"), (0o100, "x"),
                                           (0o040, "r"), (0o020, "w"), (0o010, "x"),
                                           (0o004, "r"), (0o002, "w"), (0o001, "x")]
        for (bit, symbol) in symbols {
            mode.append(permissions & bit == bit ? symbol : "-")
        }
        return "\(mode) \(String(format: "%8d", size)) \(name)\n"
    }

    private func destinationURL(_ destination: URL, sourceName: String) -> URL {
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: destination.path, isDirectory: &isDirectory), isDirectory.boolValue {
            return destination.appendingPathComponent(sourceName)
        }
        return destination
    }

    private func url(for path: String) -> URL? {
        let components = pathComponents(for: path)
        var target = rootURL
        if !components.isEmpty {
            target.appendPathComponent(components.joined(separator: "/"))
        }

        let canonicalRoot = rootURL.standardizedFileURL.resolvingSymlinksInPath().path
        let canonicalTarget = target.standardizedFileURL.resolvingSymlinksInPath().path
        guard canonicalTarget == canonicalRoot || canonicalTarget.hasPrefix(canonicalRoot + "/") else {
            return nil
        }
        return target
    }

    private func pathComponents(for path: String) -> [String] {
        var components = path.hasPrefix("/") ? [] : workingDirectory
        for component in path.split(separator: "/") {
            if component == "." || component.isEmpty { continue }
            if component == ".." {
                if !components.isEmpty { components.removeLast() }
            } else {
                components.append(String(component))
            }
        }
        return components
    }

    private static func tokenize(_ line: String) throws -> [String] {
        var arguments: [String] = []
        var current = ""
        var quote: Character?
        var escaped = false
        var started = false

        for character in line {
            if escaped {
                current.append(character)
                escaped = false
                started = true
            } else if character == "\\", quote != "'" {
                escaped = true
                started = true
            } else if let activeQuote = quote {
                if character == activeQuote {
                    quote = nil
                } else {
                    current.append(character)
                }
                started = true
            } else if character == "'" || character == "\"" {
                quote = character
                started = true
            } else if character.isWhitespace {
                if started {
                    arguments.append(current)
                    current = ""
                    started = false
                }
            } else {
                current.append(character)
                started = true
            }
        }

        if escaped { current.append("\\") }
        if quote != nil { throw ShellParseError.unmatchedQuote }
        if started { arguments.append(current) }
        return arguments
    }

    private static func wcLine(lines: Int, words: Int, bytes: Int, name: String) -> String {
        String(format: "%7ld %7ld %7ld %@\n", Int64(lines), Int64(words), Int64(bytes), name)
    }
}

private enum ShellParseError: Error {
    case unmatchedQuote
}
