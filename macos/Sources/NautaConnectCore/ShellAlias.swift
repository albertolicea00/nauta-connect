import Foundation

public enum ShellAlias {
    public enum InstallError: Error {
        case cliMissing
        case existingAlias
        case invalidPath
    }

    /// Installs the alias in the user's zsh startup file without duplicating it.
    public static func install(executable: URL, configuration: URL) throws {
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw InstallError.cliMissing
        }
        let path = executable.path
        guard !path.contains("\n"), !path.contains("\r") else {
            throw InstallError.invalidPath
        }
        // zsh parses the definition now and the resulting command on each invocation.
        let aliasLine = "alias nauta=" + quote(quote(path))
        let file = configuration.resolvingSymlinksInPath()
        let existing: String
        do {
            existing = try String(contentsOf: file, encoding: .utf8)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain &&
            error.code == NSFileReadNoSuchFileError {
            existing = ""
        }
        let lines = existing.split(whereSeparator: \.isNewline)
        if lines.contains(where: { $0.trimmingCharacters(in: .whitespaces) == aliasLine }) {
            return
        }
        if existing.range(of: #"(?m)^\s*alias[ \t]+(?:-\w+[ \t]+)*['"]?nauta['"]?="#,
                          options: .regularExpression) != nil {
            throw InstallError.existingAlias
        }
        let separator = existing.isEmpty || existing.hasSuffix("\n") ? "" : "\n"
        try (existing + separator + "\n# NautaConnect CLI\n" + aliasLine + "\n")
            .write(to: file, atomically: true, encoding: .utf8)
    }

    private static func quote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
