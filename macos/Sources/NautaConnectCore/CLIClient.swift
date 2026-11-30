import Darwin
import Foundation

public struct CLIStatus: Decodable {
    public enum State: String, Decodable {
        case inactive, active, exhausted, unknown
    }

    public let status: State
    public let username: String?
    public let elapsedSeconds: Int?
    public let remaining: String?

    enum CodingKeys: String, CodingKey {
        case status, username, remaining
        case elapsedSeconds = "elapsed_seconds"
    }
}

public struct CLILoginProgress: Decodable, Sendable {
    let kind: String
    public let message: String
    public let attempt: Int
    public let total: Int
    private let nextAttemptUnixMilliseconds: Double?

    enum CodingKeys: String, CodingKey {
        case kind, message, attempt, total
        case nextAttemptUnixMilliseconds = "next_attempt_unix_ms"
    }

    public var nextAttempt: Date? {
        nextAttemptUnixMilliseconds.map { Date(timeIntervalSince1970: $0 / 1000) }
    }
}

public struct CLIClient {
    private let executable: URL

    public static var bundledExecutable: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/nauta")
    }

    public init(executable: URL = CLIClient.bundledExecutable) {
        self.executable = executable
    }

    public func status(language: Language) async throws -> CLIStatus {
        let result = try await run(["status", "--json"], language: language)
        if (result.code == 0 || result.code == 1),
           let status = try? JSONDecoder().decode(CLIStatus.self, from: result.output) {
            return status
        }
        throw CLIError(message: result.message)
    }

    public func login(
        username: String, password: String, language: Language, retries: Int = 3,
        progress: (@MainActor @Sendable (CLILoginProgress) -> Void)? = nil
    ) async throws {
        guard !password.contains("\n"), !password.contains("\r") else {
            throw CLIError(message: L10n.t(.invalidPassword))
        }
        let result = try await run(
            ["login", "--user=\(username)", "--password-stdin", "--retries", String(retries), "--progress-json"],
            language: language, input: Data((password + "\n").utf8), progress: progress
        )
        if result.code == 130 { throw CancellationError() }
        guard result.code == 0 else { throw CLIError(message: result.message) }
    }

    public func adopt(pageSource: String, username: String, language: Language) async throws {
        let result = try await run(["adopt", "--user=\(username)"], language: language,
                                   input: Data(pageSource.utf8))
        guard result.code == 0 else { throw CLIError(message: result.message) }
    }

    public func logout(language: Language) async throws {
        let result = try await run(["logout"], language: language)
        guard result.code == 0 else { throw CLIError(message: result.message) }
    }

    private struct Result {
        let code: Int32
        let output: Data

        var message: String {
            String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private func run(
        _ arguments: [String], language: Language, input: Data? = nil,
        progress: (@MainActor @Sendable (CLILoginProgress) -> Void)? = nil
    ) async throws -> Result {
        let executable = self.executable
        let unavailable = L10n.t(.cliUnavailable)
        let control = ProcessControl()
        return try await withTaskCancellationHandler {
            try await Task.detached(priority: .userInitiated) {
                let process = Process()
                let output = Pipe()
                let stdin = Pipe()
                process.executableURL = executable
                process.arguments = arguments
                var environment = ProcessInfo.processInfo.environment
                environment["NAUTA_LANGUAGE"] = language.rawValue
                process.environment = environment
                process.standardOutput = output
                process.standardError = output
                process.standardInput = stdin
                let exit = AsyncStream<Int32> { continuation in
                    process.terminationHandler = { task in
                        continuation.yield(task.terminationStatus)
                        continuation.finish()
                    }
                }
                do {
                    try control.start(process)
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    throw CLIError(message: unavailable)
                }
                try? stdin.fileHandleForReading.close()
                if let input {
                    _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
                    try? stdin.fileHandleForWriting.write(contentsOf: input)
                }
                try? stdin.fileHandleForWriting.close()
                let reader = output.fileHandleForReading
                var data = Data()
                if arguments.first == "login" {
                    let decoder = JSONDecoder()
                    var pending = Data()
                    while true {
                        let chunk = reader.availableData
                        if chunk.isEmpty { break }
                        pending.append(chunk)
                        while let newline = pending.firstIndex(of: 0x0A) {
                            let line = Data(pending[..<newline])
                            pending.removeSubrange(...newline)
                            if let event = try? decoder.decode(CLILoginProgress.self, from: line),
                               event.kind == "login_progress" {
                                await progress?(event)
                            } else {
                                data.append(line)
                                data.append(0x0A)
                            }
                        }
                    }
                    data.append(pending)
                } else {
                    data = reader.readDataToEndOfFile()
                }
                var exitStatus = exit.makeAsyncIterator()
                guard let code = await exitStatus.next() else {
                    throw CLIError(message: unavailable)
                }
                let result = Result(code: code, output: data)
                if result.code != 0 && result.message.isEmpty {
                    if control.wasInterrupted { throw CancellationError() }
                    throw CLIError(message: unavailable)
                }
                return result
            }.value
        } onCancel: {
            control.interrupt()
        }
    }
}

/// Serializes cancellation with launch on the background worker.
private final class ProcessControl: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var interrupted = false

    var wasInterrupted: Bool {
        lock.lock()
        defer { lock.unlock() }
        return interrupted
    }

    func start(_ process: Process) throws {
        lock.lock()
        defer { lock.unlock() }
        if interrupted { throw CancellationError() }
        try process.run()
        self.process = process
    }

    func interrupt() {
        lock.lock()
        defer { lock.unlock() }
        interrupted = true
        if let process, process.isRunning { process.interrupt() }
    }
}

private struct CLIError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
