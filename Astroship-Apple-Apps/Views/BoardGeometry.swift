//  BoardGeometry.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Pure geometry behind the board, so the rules can be tested without a screen: which cell is under a touch or an Apple Pencil tip (MECH-002, INTE-007), how big a glyph may grow with Dynamic Type (INTE-006), and whether two panes sit side by side or stacked (INTE-008, DECISIONS D-06).

import CoreGraphics
import Foundation

/** BoardGeometry is the pure arithmetic behind the board: which cell is under a point, glyph size, and pane arrangement. */
nonisolated enum BoardGeometry {

    /// The cell under a point measured from the top-left of the grid, or nil when the point is outside the grid. A touch in the 2-point gap between cells goes to the cell on its left / above, so no touch is lost.
    static func cell(at point: CGPoint, cell: CGFloat, spacing: CGFloat, layer: Int) -> GridPoint? {
        // Compared as numbers before any Int conversion: an infinite or NaN point (a gesture glitch) must not trap.
        guard cell > 0, point.x.isFinite, point.y.isFinite, point.x >= 0, point.y >= 0 else { return nil }
        let pitch = cell + spacing
        let column = floor(point.x / pitch), row = floor(point.y / pitch)
        guard column < CGFloat(GRID_CONSTANTS.WIDTH), row < CGFloat(GRID_CONSTANTS.HEIGHT) else { return nil }
        return GridPoint(x: Int(column), y: Int(row), z: layer)
    }

    /// Font size for a cell's text glyph: 45% of the cell at the default text size, growing with Dynamic Type (`scale` is 1 at the default size) but never past 80% of the cell, so the glyph always fits (INTE-006).
    static func glyphFontSize(cell: CGFloat, scale: CGFloat) -> CGFloat {
        min(cell * 0.8, cell * 0.45 * max(scale, 1))
    }

    // How the two boards are arranged.
    enum Arrangement: Equatable {
        case sideBySide
        case stacked
    }

    /// Two panes side by side when the space is wider than tall; stacked otherwise. A compact-width window that is taller than wide always stacks. Keyed to the geometry and the size class, because no public fold API exists for a dual-screen iPhone (D-06).
    static func arrangement(size: CGSize, horizontalCompact: Bool) -> Arrangement {
        arrangement(size: size, horizontalCompact: horizontalCompact, current: nil)
    }

    /// Arrangement with hysteresis: during a rotation the reported size sweeps through near-square values, and flipping panes back and forth mid-rotation is what made the grids jump and sit off-centre. Once an arrangement is on screen it only changes when the new shape is unambiguous (5% past square, or the regular-width threshold crossed by the same margin), so one rotation causes at most one rearrangement, at a size where the new arrangement already fits.
    static func arrangement(size: CGSize, horizontalCompact: Bool, current: Arrangement?) -> Arrangement {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return current ?? .stacked }
        let ratio = size.width / size.height
        // A tall window that is regular width (iPad portrait, wide Duo-class window) still has room for two boards side by side when it is clearly wider than one board needs: 2 x 14 cells + gap.
        let sideBySideThreshold: CGFloat = horizontalCompact ? 1 : 0.85
        switch current {
        case .sideBySide: return ratio < sideBySideThreshold * 0.95 ? .stacked : .sideBySide
        case .stacked: return ratio > sideBySideThreshold * 1.05 ? .sideBySide : .stacked
        case nil: return ratio > sideBySideThreshold ? .sideBySide : .stacked
        }
    }

    /// The exact size of the drawn grid (cells plus gaps, no title) for a cell size. Every overlay (fog, sprites, hit markers, touch) is positioned in this rectangle, so it is computed in exactly one place.
    static func boardSize(cell: CGFloat, spacing: CGFloat) -> CGSize {
        CGSize(width: CGFloat(GRID_CONSTANTS.WIDTH) * cell + CGFloat(GRID_CONSTANTS.WIDTH - 1) * spacing, height: CGFloat(GRID_CONSTANTS.HEIGHT) * cell + CGFloat(GRID_CONSTANTS.HEIGHT - 1) * spacing)
    }

    /// The largest whole-point cell for which the whole grid fits inside `size`, or 1 for a zero, negative or non-finite size (the first layout pass and mid-rotation sizes can be any of those, and they must never produce a negative or NaN cell that poisons later layout).
    static func cellSize(fitting size: CGSize, spacing: CGFloat) -> CGFloat {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return 1 }
        let columns = CGFloat(GRID_CONSTANTS.WIDTH)
        let rows = CGFloat(GRID_CONSTANTS.HEIGHT)
        let byWidth = (size.width - (columns - 1) * spacing) / columns
        let byHeight = (size.height - (rows - 1) * spacing) / rows
        return max(1, floor(min(byWidth, byHeight)))
    }

    /// The space one board (title included) gets inside `container` under an arrangement: half the container minus the gap on the shared axis, the full container on the other, with the title height always reserved so the grid itself is what gets centred in the remaining space. Clamped at zero so a transient tiny container cannot hand back a negative pane.
    static func paneSize(container: CGSize, arrangement: Arrangement, gap: CGFloat, titleHeight: CGFloat) -> CGSize {
        switch arrangement {
        case .sideBySide: return CGSize(width: max(0, (container.width - gap) / 2), height: max(0, container.height - titleHeight))
        case .stacked: return CGSize(width: max(0, container.width), height: max(0, (container.height - gap) / 2 - titleHeight))
        }
    }

    /// True once a container is big enough to lay a board out in. The first pass after a screen loads (and some mid-rotation passes) report a zero or placeholder size; drawing the grid at cell size 1 in a corner for that pass is the off-centre flash on load, so callers hold the board invisible until this is true and then draw it once, centred, at its real size.
    static func isUsable(container: CGSize) -> Bool {
        container.width.isFinite && container.height.isFinite && container.width >= 120 && container.height >= 120
    }

    /// Where content of `content` size sits inside `container` when centred on both axes, never negative. The whole-point cell size always leaves a few points of slack; centring splits that slack evenly instead of dumping it on one side, which is what left the grids visibly off-centre.
    static func centeredOrigin(container: CGSize, content: CGSize) -> CGPoint {
        CGPoint(x: max(0, (container.width - content.width) / 2), y: max(0, (container.height - content.height) / 2))
    }
}
