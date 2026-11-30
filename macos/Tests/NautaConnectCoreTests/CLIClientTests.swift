import Foundation
import XCTest
@testable import NautaConnectCore

final class CLIClientTests: XCTestCase {
    func testUnknownSessionRemainsAvailableForLogout() async throws {
        let client = try makeClient(script: """
        [ "$*" = '--lang es status --json' ] || exit 2
        printf '%s\\n' '{"status":"unknown","username":"test","elapsed_seconds":30,"remaining":null}'
        exit 1
        """)
        let status = try await client.status(language: .spanish)
        XCTAssertEqual(status.status, .unknown)
        XCTAssertEqual(status.username, "test")
        XCTAssertEqual(status.elapsedSeconds, 30)
        XCTAssertNil(status.remaining)
    }

    func testLoginPassesPasswordOnlyThroughStandardInput() async throws {
        let client = try makeClient(script: """
        [ "$*" = '--lang en login --user=test --password-stdin' ] || exit 2
        IFS= read -r password
        [ "$password" = 'synthetic value' ] || exit 3
        """)
        try await client.login(username: "test", password: "synthetic value", language: .english)
    }

    func testAdoptPassesPageSourceOnlyThroughStandardInput() async throws {
        let client = try makeClient(script: """
        [ "$*" = '--lang es adopt --user=test' ] || exit 2
        [ "$(cat)" = '<form>synthetic session</form>' ] || exit 3
        """)
        try await client.adopt(pageSource: "<form>synthetic session</form>", username: "test", language: .spanish)
    }

    func testLogoutPropagatesCLIError() async throws {
        let client = try makeClient(script: """
        [ "$*" = '--lang en logout' ] || exit 2
        printf '%s\\n' 'Logout was not confirmed.' >&2
        exit 1
        """)
        do {
            try await client.logout(language: .english)
            XCTFail("Expected logout failure")
        } catch {
            XCTAssertEqual(error.localizedDescription, "Logout was not confirmed.")
        }
    }

    private func makeClient(script: String) throws -> CLIClient {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("nauta")
        try ("#!/bin/sh\n" + script + "\n").write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        return CLIClient(executable: executable)
    }
}
