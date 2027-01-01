//  VoiceCommand.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  The VoiceCommand seam (INTE-009). A voice interface (Siri through AppIntents, INTE-010, or any speech driver) turns what the player said into a VoiceCommand and hands it to a VoiceCommandReceiver. The receiver is a view model (SoloMatch), so BattleView is never rewritten to add voice. Coordinates are spoken as a letter and a number, like C5 (row C, column 5); the game rules count from 0 and the layer stays in the backend only. TODO: Add connection to 3D UI elements for v2027.3

import Foundation

/** What the player can ask for by voice. */
nonisolated enum VoiceCommand: Equatable, Sendable {
    // Fire at a cell. Row, column and layer are the 1-based numbers a person says.
    case fire(row: Int, column: Int, layer: Int)
    case startBattle
    case shuffleFleet
    // Read the newest event and whose turn it is.
    case status

    // The board cell for a `.fire` command, or nil for the other commands or a number below 1.
    var point: GridPoint? {
        guard case let .fire(row, column, layer) = self, row >= 1, column >= 1, layer >= 1 else { return nil }
        return GridPoint(x: column - 1, y: row - 1, z: layer - 1)
    }
}

/** What happened when a command was handled. `spoken` is a full sentence for a voice assistant to read out. */
nonisolated struct VoiceCommandOutcome: Equatable, Sendable {
    var accepted: Bool
    var spoken: String
}

/** Anything that can be driven by voice commands. `SoloMatch` is the one for solo play. */
@MainActor protocol VoiceCommandReceiver: AnyObject {
    /// Runs one command and answers in a sentence a voice assistant can read out.
    func handle(_ command: VoiceCommand) -> VoiceCommandOutcome
}

/** A source of voice commands: Siri, a speech recogniser, or a fake in a test. */
@MainActor protocol VoiceCommandDriver: AnyObject {
    // Where recognised commands go.
    var receiver: (any VoiceCommandReceiver)? { get set }
    /// Starts listening for commands.
    func start()
    /// Stops listening.
    func stop()
}

/** Turns a spoken phrase into a command.
    - "fire at C5", "fire at row 3 column 4", "start battle", "shuffle fleet", "status".
    - Layer defaults to 1 and is never asked for, because 2D-only matches have one layer.
    - Returns nil for anything it does not understand; the driver should ask the player to repeat.
 */
nonisolated enum VoiceCommandParser {
    private static let numberWords: [String: Int] = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14,]

    /// Parses one phrase.
    static func parse(_ phrase: String) -> VoiceCommand? {
        let words = phrase.lowercased().split(whereSeparator: { !($0.isLetter || $0.isNumber) }).map(String.init)
        guard !words.isEmpty else { return nil }
        let joined = words.joined(separator: " ")

        if joined.contains("start battle") || joined == "start" || joined.contains("begin battle") { return .startBattle }
        if joined.contains("shuffle") { return .shuffleFleet }
        if joined == "status" || joined.contains("what happened") || joined.contains("whose turn") { return .status }

        guard words.contains("fire") || words.contains("shoot") else { return nil }
        if let coordinate = words.lazy.compactMap({ Self.coordinate($0) }).first { return .fire(row: coordinate.row, column: coordinate.column, layer: GRID_CONSTANTS.ONLY_2D + 1) }
        guard let row = number(after: ["row"], in: words), let column = number(after: ["column", "col"], in: words) else { return nil }
        // No spoken layer means the one drawn layer, in 1-based spoken counting (D-04).
        let layer = number(after: ["layer"], in: words) ?? (GRID_CONSTANTS.ONLY_2D + 1)
        return .fire(row: row, column: column, layer: layer)
    }

    // A letter-and-number coordinate like "c5": row letter (a is row 1), then the column number.
    private static func coordinate(_ word: String) -> (row: Int, column: Int)? {
        guard let first = word.first, first.isLetter, let ascii = first.asciiValue, ascii >= 97, ascii < 97 + 26, let column = Int(word.dropFirst()), column >= 1 else { return nil }
        return (row: Int(ascii - 96), column: column)
    }

    // The number written right after one of the keywords, as digits or as a word.
    private static func number(after keywords: [String], in words: [String]) -> Int? {
        for (index, word) in words.enumerated() where keywords.contains(word) && index + 1 < words.count {
            let next = words[index + 1]
            if let value = Int(next) ?? numberWords[next] { return value }
        }
        return nil
    }
}
