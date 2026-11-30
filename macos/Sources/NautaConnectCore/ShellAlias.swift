import Foundation

public enum ShellAlias {
    public enum Command: String, CaseIterable {
        case nauta, nautaconnect
    }

    public enum InstallError: Error {
        case cliMissing
        case existingAlias(Command)
        case invalidPath
    }

    /// Installs the alias in the user's zsh startup file without duplicating it.
    public static func install(commands: [Command] = [.nauta], executable: URL, configuration: URL) throws {
        guard !commands.isEmpty else { return }
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw InstallError.cliMissing
        }
        let path = executable.path
        guard !path.contains("\n"), !path.contains("\r") else {
            throw InstallError.invalidPath
        }
        // zsh parses the definition now and the resulting command on each invocation.
        let quoted = quote(quote(path))
        let file = configuration.resolvingSymlinksInPath()
        let existing: String
        do {
            existing = try String(contentsOf: file, encoding: .utf8)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain &&
            error.code == NSFileReadNoSuchFileError {
            existing = ""
        }
        let lines = existing.split(whereSeparator: \.isNewline)
        var additions: [String] = []
        for command in Command.allCases where commands.contains(command) {
            let name = command.rawValue
            let aliasLine = "alias \(name)=" + quoted
            if lines.contains(where: { $0.trimmingCharacters(in: .whitespaces) == aliasLine }) {
                continue
            }
            let definition = #"(?m)^\s*alias[ \t]+(?:-\w+[ \t]+)*['"]?\#(name)['"]?="#
            if existing.range(of: definition, options: .regularExpression) != nil {
                throw InstallError.existingAlias(command)
            }
            additions.append(aliasLine)
        }
        guard !additions.isEmpty else { return }
        let separator = existing.isEmpty || existing.hasSuffix("\n") ? "" : "\n"
        let block = additions.joined(separator: "\n")
        try (existing + separator + "\n# NautaConnect CLI\n" + block + "\n")
            .write(to: file, atomically: true, encoding: .utf8)
    }

    private static func quote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
