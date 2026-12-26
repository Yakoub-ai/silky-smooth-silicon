import Foundation

public struct CommandResult: Sendable {
    public let status: Int32
    public let output: String
    public let errorOutput: String
    public var succeeded: Bool { status == 0 }

    public init(status: Int32, output: String, errorOutput: String) {
        self.status = status
        self.output = output
        self.errorOutput = errorOutput
    }

    /// The last error line without its "ERROR" label, for showing to people.
    public var message: String {
        let line = errorOutput.split(separator: "\n").last.map(String.init) ?? "Something went wrong."
        return line.hasPrefix("ERROR ") ? String(line.dropFirst(6)) : line
    }
}

public enum Command {
    /// Exit code of the silky command when an admin prompt is dismissed.
    public static let cancelled: Int32 = 77

    /// Runs a program away from the main thread and collects its output.
    public static func run(_ executable: String, _ arguments: [String], input: String? = nil) async -> CommandResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: runBlocking(executable, arguments, input: input))
            }
        }
    }

    static func runBlocking(_ executable: String, _ arguments: [String], input: String?) -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice

        // Input goes through a file: writing to a pipe can kill this app with
        // SIGPIPE if the program exits early.
        var inputFile: URL?
        defer { if let inputFile { try? FileManager.default.removeItem(at: inputFile) } }
        do {
            if let input {
                let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                inputFile = file
                try Data(input.utf8).write(to: file)
                process.standardInput = try FileHandle(forReadingFrom: file)
            }
            try process.run()
        } catch {
            return CommandResult(status: 127, output: "", errorOutput: error.localizedDescription)
        }

        // Read both pipes at once. Reading them in turn can deadlock when the
        // second one fills up.
        var errData = Data()
        let group = DispatchGroup()
        DispatchQueue.global(qos: .userInitiated).async(group: group) {
            errData = err.fileHandleForReading.readDataToEndOfFile()
        }
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        process.waitUntilExit()
        return CommandResult(
            status: process.terminationStatus,
            output: String(decoding: outData, as: UTF8.self),
            errorOutput: String(decoding: errData, as: UTF8.self)
        )
    }
}

/// The silky command bundled inside the app. Every change to the Mac goes
/// through it, so the app and the command line always behave the same.
public struct SilkyCLI: Sendable {
    public let path: String

    public init(path: String) { self.path = path }

    public func run(_ arguments: [String], input: String? = nil) async -> CommandResult {
        await Command.run("/bin/bash", [path] + arguments, input: input)
    }
}
