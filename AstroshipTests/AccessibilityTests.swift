//  AccessibilityTests.swift
//
//  INTE-003 (shape and label, never colour alone) and INTE-004 (a VoiceOver label for every CellState),
//  as SYSA-001 requires. Also the hidden-information rule for the screen (SOFT-012's twin).

import XCTest
@testable import Astroship_Apple_Apps

final class AccessibilityTests: XCTestCase {

    func testEveryCellStateHasADistinctSymbolAndWord() {
        let symbols = CellState.allCases.map(\.symbol)
        let words = CellState.allCases.map(\.accessibilityLabel)
        XCTAssertEqual(Set(symbols).count, CellState.allCases.count, "two states share a symbol")
        XCTAssertEqual(Set(words).count, CellState.allCases.count, "two states share a VoiceOver word")
    }

    func testPRDSymbolsForEachState() {
        // INTE-003: fog "F", empty "·", hit "X", miss "O", radar "R" (ship is drawn as an outline shape).
        XCTAssertEqual(CellState.fog.symbol, "F")
        XCTAssertEqual(CellState.empty.symbol, "·")
        XCTAssertEqual(CellState.hit.symbol, "X")
        XCTAssertEqual(CellState.miss.symbol, "O")
        XCTAssertEqual(CellState.radar.symbol, "R")
    }

    func testVoiceOverLabelNamesPositionAndStateForEveryCell() {
        let point = GridPoint(x: 4, y: 3, z: 1)
        for state in CellState.allCases {
            let label = state.label(at: point)
            // The board is zero-based; people hear it from 1 (D-04): (4, 3, 1) is Row 4, Column 5, Layer 2.
            XCTAssertTrue(label.contains("Row 4"), label)
            XCTAssertTrue(label.contains("Column 5"), label)
            XCTAssertTrue(label.contains("Layer 2"), label)
            XCTAssertTrue(label.hasSuffix(state.accessibilityLabel), label)
        }
    }

    func testLabelsNeverRelyOnColourNames() {
        let colours = ["red", "green", "blue", "yellow", "orange", "cyan", "white", "black", "grey", "gray"]
        for state in CellState.allCases {
            for colour in colours {
                XCTAssertFalse(state.accessibilityLabel.lowercased().contains(colour), "\(state) label names a colour")
            }
        }
    }

    func testFogCloudPuffsAreDeterministicAndCrossCellBoundaries() {
        // Fog renders as a cloud, not the letter "F": puffs are wider than a
        // cell (so they bleed between cells) and identical on every redraw.
        let points = [GridPoint(x: 0, y: 0, z: 0), GridPoint(x: 7, y: 5, z: 0), GridPoint(x: 13, y: 9, z: 0)]
        let cell: CGFloat = 30
        let puffs = FogCloudView.puffs(for: points, cell: cell, spacing: BoardView.spacing)
        XCTAssertEqual(puffs.count, points.count * FogCloudView.puffsPerCell)
        XCTAssertEqual(puffs, FogCloudView.puffs(for: points, cell: cell, spacing: BoardView.spacing),
                       "the cloud must not rearrange between redraws")
        for puff in puffs {
            XCTAssertGreaterThan(puff.size.width, cell, "a puff must spill across a cell boundary")
            XCTAssertGreaterThan(puff.opacity, 0)
            XCTAssertLessThan(puff.opacity, 0.5, "fog stays translucent so markers under it remain readable")
        }
        XCTAssertTrue(FogCloudView.puffs(for: [], cell: cell, spacing: BoardView.spacing).isEmpty,
                      "no fog cells, no cloud")
    }

    func testAnUnhitShipLooksLikeFogOnTheEnemyGrid() {
        XCTAssertEqual(CellState.ship.asSeenOnEnemyGrid, .fog)
        for state in CellState.allCases where state != .ship {
            XCTAssertEqual(state.asSeenOnEnemyGrid, state, "\(state) is public information and must stay visible")
        }
    }
}
