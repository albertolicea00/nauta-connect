import Foundation
import XCTest
@testable import NautaConnectCore

final class ShellAliasTests: XCTestCase {
    func testAliasWorksWithSpacesAndQuotesAndDoesNotDuplicate() throws {
        let directory = try makeDirectory()
        let executable = directory.appendingPathComponent("Nauta's app/nauta")
        try FileManager.default.createDirectory(at: executable.deletingLastPathComponent(),
                                               withIntermediateDirectories: false)
        try Data("#!/bin/sh\nprintf '%s' \"$1\"\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let configuration = directory.appendingPathComponent(".zshrc")

        try ShellAlias.install(commands: [.nauta, .nautaconnect], executable: executable, configuration: configuration)
        let firstInstall = try Data(contentsOf: configuration)
        try ShellAlias.install(commands: [.nauta, .nautaconnect], executable: executable, configuration: configuration)
        XCTAssertEqual(try Data(contentsOf: configuration), firstInstall)

        let shell = Process()
        let output = Pipe()
        shell.executableURL = URL(fileURLWithPath: "/bin/zsh")
        shell.arguments = ["-f", "-c", "source \"$1\"; eval 'nauta up'; eval 'nautaconnect connect'", "zsh", configuration.path]
        shell.standardOutput = output
        try shell.run()
        let result = output.fileHandleForReading.readDataToEndOfFile()
        shell.waitUntilExit()
        XCTAssertEqual(shell.terminationStatus, 0)
        XCTAssertEqual(String(decoding: result, as: UTF8.self), "upconnect")
    }

    func testExistingAliasIsPreserved() throws {
        let configuration = try makeDirectory().appendingPathComponent(".zshrc")
        let contents = "# My settings\nalias nauta='/usr/local/bin/nauta'\n"
        try Data(contents.utf8).write(to: configuration)
        XCTAssertThrowsError(try ShellAlias.install(commands: [.nautaconnect, .nauta], executable: URL(fileURLWithPath: "/bin/zsh"),
                                                    configuration: configuration)) { error in
            guard case ShellAlias.InstallError.existingAlias = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
        XCTAssertEqual(try String(contentsOf: configuration, encoding: .utf8), contents)
    }

    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return directory
    }
}
