//  BoardLayoutTests.swift
//
//  INTE-008: the 14x10 grid must fit the space it is given on every screen, including the Duo's outer screen.

import XCTest
@testable import Astroship_Apple_Apps

final class BoardLayoutTests: XCTestCase {

    private func gridSize(cell: CGFloat) -> CGSize {
        CGSize(width: cell * 14 + 13 * BoardView.spacing, height: cell * 10 + 9 * BoardView.spacing)
    }

    func testTheGridAlwaysFitsTheSpaceItIsGiven() {
        let spaces: [CGSize] = [CGSize(width: 402, height: 300),   // iPhone portrait pane
            CGSize(width: 440, height: 380),   // iPhone landscape pane
            CGSize(width: 466, height: 678),   // Duo outer screen, points
            CGSize(width: 626, height: 890),   // Duo inner screen
            CGSize(width: 951, height: 669),   // Duo inner screen, sideways
            CGSize(width: 100, height: 80),]
        for space in spaces {
            let cell = BoardView.cellSize(fitting: space)
            let grid = gridSize(cell: cell)
            XCTAssertLessThanOrEqual(grid.width, space.width, "grid is wider than \(space)")
            XCTAssertLessThanOrEqual(grid.height, space.height, "grid is taller than \(space)")
            XCTAssertGreaterThanOrEqual(cell, 1)
        }
    }

    func testCellIsTheLargestWholePointThatFits() {
        let space = CGSize(width: 402, height: 300)
        let cell = BoardView.cellSize(fitting: space)
        let bigger = gridSize(cell: cell + 1)
        XCTAssertTrue(bigger.width > space.width || bigger.height > space.height, "a larger cell would still fit")
    }

    func testAZeroSizedSpaceDoesNotCrash() {
        XCTAssertEqual(BoardView.cellSize(fitting: .zero), 1)
    }

    func testTransientSizesNeverPoisonTheCellSize() {
        for space in [CGSize(width: -10, height: 100), CGSize(width: CGFloat.nan, height: 100), CGSize(width: 100, height: CGFloat.infinity)] {
            XCTAssertEqual(BoardView.cellSize(fitting: space), 1)
            XCTAssertFalse(BoardGeometry.isUsable(container: space))
        }
        XCTAssertFalse(BoardGeometry.isUsable(container: .zero))
        XCTAssertTrue(BoardGeometry.isUsable(container: CGSize(width: 402, height: 300)))
    }

    func testCentringSplitsTheSlackEvenly() {
        let container = CGSize(width: 402, height: 300)
        let cell = BoardView.cellSize(fitting: container)
        let board = BoardGeometry.boardSize(cell: cell, spacing: BoardView.spacing)
        let origin = BoardGeometry.centeredOrigin(container: container, content: board)
        XCTAssertEqual(origin.x, (container.width - board.width) / 2, accuracy: 0.001)
        XCTAssertEqual(origin.y, (container.height - board.height) / 2, accuracy: 0.001)
        XCTAssertEqual(BoardGeometry.centeredOrigin(container: .zero, content: board), .zero)
    }

    func testPaneReservesTheTitleAndNeverGoesNegative() {
        let side = BoardGeometry.paneSize(container: CGSize(width: 800, height: 400), arrangement: .sideBySide, gap: 12, titleHeight: BoardView.titleHeight)
        XCTAssertEqual(side.width, 394)
        XCTAssertEqual(side.height, 400 - BoardView.titleHeight)
        let stacked = BoardGeometry.paneSize(container: CGSize(width: 400, height: 800), arrangement: .stacked, gap: 12, titleHeight: BoardView.titleHeight)
        XCTAssertEqual(stacked.width, 400)
        XCTAssertEqual(stacked.height, 394 - BoardView.titleHeight)
        XCTAssertEqual(BoardGeometry.paneSize(container: .zero, arrangement: .stacked, gap: 12, titleHeight: BoardView.titleHeight), .zero)
    }

    func testRotationDoesNotFlipFlopNearSquare() {
        // Mid-rotation sizes sweep through square: the on-screen arrangement holds until the new shape is unambiguous, so one rotation rearranges at most once.
        XCTAssertEqual(BoardGeometry.arrangement(size: CGSize(width: 500, height: 510), horizontalCompact: true, current: .sideBySide), .sideBySide)
        XCTAssertEqual(BoardGeometry.arrangement(size: CGSize(width: 400, height: 600), horizontalCompact: true, current: .sideBySide), .stacked)
        XCTAssertEqual(BoardGeometry.arrangement(size: CGSize(width: 510, height: 500), horizontalCompact: true, current: .stacked), .stacked)
        XCTAssertEqual(BoardGeometry.arrangement(size: CGSize(width: 600, height: 400), horizontalCompact: true, current: .stacked), .sideBySide)
        XCTAssertEqual(BoardGeometry.arrangement(size: .zero, horizontalCompact: true, current: .sideBySide), .sideBySide)
    }

    // The alignment theory, stated once: for any container, the two-board block (or one placement board) is sized from the container alone, fits inside it, and is placed so the leftover slack is split evenly on opposite sides. These tests sweep the sizes a rotation actually passes through, plus the degenerate first-pass sizes, and assert all three parts every time.
    private func twoBoardContent(container: CGSize, arrangement: BoardGeometry.Arrangement) -> CGSize {
        let pane = BoardGeometry.paneSize(container: container, arrangement: arrangement, gap: 12, titleHeight: BoardView.titleHeight)
        let cell = BoardView.cellSize(fitting: pane)
        let board = BoardGeometry.boardSize(cell: cell, spacing: BoardView.spacing)
        return arrangement == .sideBySide ? CGSize(width: board.width * 2 + 12, height: board.height + BoardView.titleHeight) : CGSize(width: board.width, height: (board.height + BoardView.titleHeight) * 2 + 12)
    }

    func testTwoBoardsFitAndCentreAcrossPortraitLandscapeAndRotation() {
        // Portrait, landscape, near-square mid-rotation, Duo outer/inner, iPad, and a small split-view pane.
        let containers: [CGSize] = [CGSize(width: 402, height: 700), CGSize(width: 700, height: 402), CGSize(width: 500, height: 500), CGSize(width: 510, height: 490), CGSize(width: 490, height: 510), CGSize(width: 466, height: 678), CGSize(width: 678, height: 466), CGSize(width: 626, height: 890), CGSize(width: 951, height: 669), CGSize(width: 820, height: 1180), CGSize(width: 1180, height: 820), CGSize(width: 320, height: 480), CGSize(width: 480, height: 320)]
        for container in containers {
            for compact in [true, false] {
                let arrangement = BoardGeometry.arrangement(size: container, horizontalCompact: compact)
                let content = twoBoardContent(container: container, arrangement: arrangement)
                XCTAssertLessThanOrEqual(content.width, container.width, "boards overflow \(container) compact=\(compact)")
                XCTAssertLessThanOrEqual(content.height, container.height, "boards overflow \(container) compact=\(compact)")
                let origin = BoardGeometry.centeredOrigin(container: container, content: content)
                XCTAssertEqual(origin.x, container.width - content.width - origin.x, accuracy: 0.001, "left/right margins differ in \(container)")
                XCTAssertEqual(origin.y, container.height - content.height - origin.y, accuracy: 0.001, "top/bottom margins differ in \(container)")
                XCTAssertGreaterThanOrEqual(origin.x, 0)
                XCTAssertGreaterThanOrEqual(origin.y, 0)
            }
        }
    }

    func testRotationSweepNeverOverflowsOrDecentres() {
        // A rotation sweeps width and height continuously between portrait and landscape; every intermediate size must satisfy the same fit-and-centre rules, with the arrangement carried over (hysteresis) exactly as BattleBoardsView does.
        var arrangement: BoardGeometry.Arrangement? = .stacked
        for step in 0 ... 40 {
            let fraction = CGFloat(step) / 40
            let container = CGSize(width: 402 + (800 - 402) * fraction, height: 800 - (800 - 402) * fraction)
            arrangement = BoardGeometry.arrangement(size: container, horizontalCompact: true, current: arrangement)
            let content = twoBoardContent(container: container, arrangement: arrangement!)
            XCTAssertLessThanOrEqual(content.width, container.width, "overflow at rotation step \(step) \(container)")
            XCTAssertLessThanOrEqual(content.height, container.height, "overflow at rotation step \(step) \(container)")
            let origin = BoardGeometry.centeredOrigin(container: container, content: content)
            XCTAssertEqual(origin.x * 2 + content.width, container.width, accuracy: 0.001, "decentred at rotation step \(step)")
            XCTAssertEqual(origin.y * 2 + content.height, container.height, accuracy: 0.001, "decentred at rotation step \(step)")
        }
        XCTAssertEqual(arrangement, .sideBySide, "a full rotation to landscape ends side by side")
    }

    func testInitialAndTinySizesAreSafeAndHidden() {
        // First layout pass, placeholder and split-view slivers: no crash, no negative geometry, and isUsable keeps the board hidden until a real size arrives.
        for container in [CGSize.zero, CGSize(width: 1, height: 1), CGSize(width: 50, height: 900), CGSize(width: 900, height: 50), CGSize(width: 119, height: 119)] {
            XCTAssertFalse(BoardGeometry.isUsable(container: container), "\(container) should not draw yet")
            let pane = BoardGeometry.paneSize(container: container, arrangement: .stacked, gap: 12, titleHeight: BoardView.titleHeight)
            XCTAssertGreaterThanOrEqual(pane.width, 0)
            XCTAssertGreaterThanOrEqual(pane.height, 0)
            XCTAssertGreaterThanOrEqual(BoardView.cellSize(fitting: pane), 1)
            let origin = BoardGeometry.centeredOrigin(container: container, content: twoBoardContent(container: container, arrangement: .stacked))
            XCTAssertGreaterThanOrEqual(origin.x, 0)
            XCTAssertGreaterThanOrEqual(origin.y, 0)
        }
        XCTAssertTrue(BoardGeometry.isUsable(container: CGSize(width: 120, height: 120)))
    }

    func testSinglePlacementBoardFitsAndCentres() {
        for container in [CGSize(width: 402, height: 600), CGSize(width: 800, height: 350), CGSize(width: 466, height: 678), CGSize(width: 951, height: 669)] {
            let cell = BoardView.cellSize(fitting: CGSize(width: container.width, height: max(0, container.height - BoardView.titleHeight)))
            let board = BoardGeometry.boardSize(cell: cell, spacing: BoardView.spacing)
            let content = CGSize(width: board.width, height: board.height + BoardView.titleHeight)
            XCTAssertLessThanOrEqual(content.width, container.width)
            XCTAssertLessThanOrEqual(content.height, container.height)
            let origin = BoardGeometry.centeredOrigin(container: container, content: content)
            XCTAssertEqual(origin.x * 2 + content.width, container.width, accuracy: 0.001)
            XCTAssertEqual(origin.y * 2 + content.height, container.height, accuracy: 0.001)
        }
    }

    func testCellSizeIsDeterministicAndMonotonic() {
        // Same container, same cell, every time (no dependence on call order or stale state), and a bigger container never yields a smaller cell.
        var previous: CGFloat = 0
        for width in stride(from: CGFloat(200), through: 1000, by: 50) {
            let size = CGSize(width: width, height: width * 0.75)
            let cell = BoardView.cellSize(fitting: size)
            XCTAssertEqual(cell, BoardView.cellSize(fitting: size))
            XCTAssertGreaterThanOrEqual(cell, previous)
            previous = cell
        }
    }
}
