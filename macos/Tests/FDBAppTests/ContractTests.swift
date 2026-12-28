// The app end of the contract: every command a screen runs must be described in
// contract/commands.json, and the contract's control vocabulary must stay closed — those are
// the kinds the app knows how to render. The CLI end is tests/test_contract.py; together the
// two ends cannot drift silently.

import Foundation
import XCTest
@testable import FDBApp

private struct ContractInput: Codable {
    let arg: String
    let control: String
}

private struct ContractCommand: Codable {
    let name: String
    let inputs: [ContractInput]
}

private struct Contract: Codable {
    let contractVersion: Int
    let controlVocabulary: [String]
    let commands: [ContractCommand]
}

final class ContractTests: XCTestCase {

    private func loadContract() throws -> Contract {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root = root.deletingLastPathComponent() }  // FDBAppTests -> Tests -> macos -> repo root
        let data = try Data(contentsOf: root.appendingPathComponent("contract/commands.json"))
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Contract.self, from: data)
    }

    func test_every_screen_runs_a_command_the_contract_describes() throws {
        let contract = try loadContract()
        let described = Set(contract.commands.map { $0.name })
        for screen in Catalog.screens {
            let command = screen.build(Values(), Facts()).argv.first ?? ""
            XCTAssertTrue(described.contains(command),
                          "the \(screen.id) screen runs '\(command)', which the contract does not describe")
        }
    }

    func test_the_contract_describes_the_commands_without_screens_too() throws {
        // mcp and update-list are the named exceptions: no screen, but described.
        let contract = try loadContract()
        let described = Set(contract.commands.map { $0.name })
        XCTAssertTrue(described.contains("mcp"), "mcp has no screen but must be described")
        XCTAssertTrue(described.contains("update-list"), "update-list has no screen but must be described")
    }

    func test_the_control_vocabulary_is_closed() throws {
        let contract = try loadContract()
        let vocabulary = Set(contract.controlVocabulary)
        for command in contract.commands {
            for input in command.inputs {
                XCTAssertTrue(vocabulary.contains(input.control),
                              "\(command.name) \(input.arg) uses control '\(input.control)', outside the vocabulary the app renders")
            }
        }
    }
}
