//  CellState.swift
//  For use with the Astroship product line of Sol-X LLC
//
//  Created by Blaze Sanders on 2026-11-06
//  For support email dev@astroship.store

// Standard libraries
import Foundation


/** The state of one cell of the battle grid.
    - GridAsset's grid states were `[[[String]]]` ("F", "X", "O", ...), and are now `[[[CellState]]]`
    - one value per cell, with thesymbol, the shape, and the accessibility label carried together.
    - Accessibility (INTE-001, v2026.1 gate): a cell is distinguished by shape + text label, never by colour alone.
    - The symbols below are the same codes Grid.swift
 */
nonisolated enum CellState: String, Codable, Equatable, CaseIterable, CustomStringConvertible {
    // Unshot, unknown. The default for every cell of a fresh grid.
    case fog = "F"
    // Known empty: no ship here, revealed without a shot (for example by radar). Not the same as `.miss`.
    case empty = "·"
    // A ship cell that has not been hit yet.
    case ship = "S"
    // A shot that hit a ship.
    case hit = "X"
    // A shot that found no ship.
    case miss = "O"
    // Revealed by a radar ping.
    case radar = "R"

    // The one-character symbol for the cell, as used in GridAsset's debug description and in tests.
    var symbol: String { rawValue }

    var description: String { rawValue }

    // The word VoiceOver and the UI use for this cell, never a colour name.
    var accessibilityLabel: String {
        switch self {
        case .fog: "fog"
        case .empty: "empty"
        case .ship: "ship"
        case .hit: "hit"
        case .miss: "miss"
        case .radar: "radar"
        }
    }

    // What the player may see of the OPPONENT's grid: a ship that has not been hit looks exactly like fog, so the screen never shows hidden information (SOFT-012 applies the same rule to the AI).
    var asSeenOnEnemyGrid: CellState { self == .ship ? .fog : self }

    /// The full VoiceOver label for this cell at a point, as a letter-and-number coordinate (rows are letters, columns are numbers from 1); the board itself stays zero-based and the layer is never announced, since Astroship is 2D only for release. TODO: Add connection to 3D UI elements for v2027.3
    func label(at point: GridPoint) -> String {
        "\(CellState.spoken(point)), \(accessibilityLabel)"
    }

    /// "C5" for the zero-based point (4, 2, 0): the row as a letter (A is the top row), then the column as a number from 1. The z layer is backend only and never shown.
    static func spoken(_ point: GridPoint) -> String {
        let row = point.y >= 0 && point.y < 26 ? String(UnicodeScalar(UInt8(65 + point.y))) : "\(point.y + 1)"
        return "\(row)\(point.x + 1)"
    }


    /// A fresh grid: every cell `.fog`. Indexed grid[z][y][x] — z layer outermost, then row y, then column x — so a shot (x, y, z) reads grid[z][y][x].
    static func freshGrid() -> [[[CellState]]] {
        [[[CellState]]](repeating: [[CellState]](repeating: [CellState](repeating: .fog, count: GRID_CONSTANTS.WIDTH), count: GRID_CONSTANTS.HEIGHT), count: GRID_CONSTANTS.DEPTH)
    }
}
