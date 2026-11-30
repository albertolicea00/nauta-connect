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

    public func login(username: String, password: String, language: Language) async throws {
        guard !password.contains("\n"), !password.contains("\r") else {
            throw CLIError(message: L10n.t(.invalidPassword))
        }
        let result = try await run(["login", "--user=\(username)", "--password-stdin"],
                                   language: language, input: Data((password + "\n").utf8))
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

    private func run(_ arguments: [String], language: Language, input: Data? = nil) async throws -> Result {
        let executable = self.executable
        let unavailable = L10n.t(.cliUnavailable)
        return try await Task.detached(priority: .userInitiated) {
            let process = Process()
            let output = Pipe()
            let stdin = Pipe()
            process.executableURL = executable
            process.arguments = ["--lang", language.rawValue] + arguments
            process.standardOutput = output
            process.standardError = output
            process.standardInput = stdin
            do {
                try process.run()
            } catch {
                throw CLIError(message: unavailable)
            }
            try? stdin.fileHandleForReading.close()
            if let input {
                _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
                try? stdin.fileHandleForWriting.write(contentsOf: input)
            }
            try? stdin.fileHandleForWriting.close()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let result = Result(code: process.terminationStatus, output: data)
            if result.code != 0 && result.message.isEmpty {
                throw CLIError(message: unavailable)
            }
            return result
        }.value
    }
}

private struct CLIError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
