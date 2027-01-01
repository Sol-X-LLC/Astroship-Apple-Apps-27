//  BoardView.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  One 14x10 layer of a battle grid, drawn from real CellState values.
//  - INTE-003: every state is told apart by SHAPE and a TEXT LABEL, never by colour alone (fog is a cloud that spills across cell boundaries, empty "·", ship outline, hit "X", miss "O", radar "R"). The fog cloud replaces the old per-cell "F" glyph; "F" remains CellState.fog's debug/test symbol only.
//  - INTE-004: every cell has a VoiceOver label naming its position and state (counted from 1), and a hint and an activate action when it can be fired at.
//  - INTE-006: honours Reduce Motion and the system's increased-contrast setting; glyphs follow Dynamic Type; the cell size is measured from the real space, so it fits the Duo's inner and outer screens in either orientation.
//  - INTE-007 / MECH-002: finger touch, Apple Pencil and a pointer share one input path: aim by touching or hovering, and the cell under the tip when it lifts is the one that is played.
//  - INTE-008: the SwiftUI grid is laid OVER the starry background, never baked into it.

import SwiftUI

/** BoardView draws one layer of a battle grid and turns touch, Apple Pencil and pointer input into a cell. */
struct BoardView: View {
    let title: String
    // grid[z][y][x]
    let grid: [[[CellState]]]
    // Which of the DEPTH layers to draw.
    let layer: Int
    // True for the opponent's grid: an unhit ship is drawn as fog.
    let hidesShips: Bool
    // Side of one square cell, in points. Use `cellSize(fitting:)` so the whole grid fits the space it is given.
    let cell: CGFloat
    // Nil makes the board read-only (my own fleet). Called with the cell the touch, Pencil or pointer lifted on.
    var onTap: ((GridPoint) -> Void)?
    // Placement mode: any cell can be tapped, not just fog.
    var tapsAnyCell = false
    // Called while a finger, Pencil or pointer is over the board with the aimed cell, and with nil when it leaves.
    var onAim: ((GridPoint?) -> Void)?
    // Cells to outline (the ship being placed). Only those on `layer` are drawn.
    var highlight: Set<GridPoint> = []
    // The fleet to draw with the Ember ship skin (ShipSkins/Ember sprites). Only drawn when `hidesShips` is false: an opponent's unhit ships stay fog, so the skin never leaks hidden information. Empty keeps the plain outline.
    var ships: [PlacedShip] = []

    static let spacing: CGFloat = 2
    // Reserved height for the title plus the gap under it, shared by every caller that budgets space for a board, so the reservation always matches what BoardView actually draws (a hard-coded guess in each caller is how the grids drifted off-centre).
    static let titleHeight: CGFloat = 34

    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    @State private var aimed: GridPoint?

    /// The largest whole-point cell for which 14 columns by 10 rows fit inside `size`. Measured, not negotiated: nothing relies on `.aspectRatio`, so the grid cannot overflow the safe area on the Duo's narrower outer screen (INTE-008).
    static func cellSize(fitting size: CGSize) -> CGFloat {
        BoardGeometry.cellSize(fitting: size, spacing: spacing)
    }

    // The exact rectangle the grid occupies, so the title, the cells and every overlay agree on one width and the board can be centred as a single rigid block.
    var boardSize: CGSize { BoardGeometry.boardSize(cell: cell, spacing: Self.spacing) }

    var body: some View {
        VStack(alignment: .center, spacing: 6) {
            Text(title).font(.headline).foregroundStyle(.white).lineLimit(1).frame(width: boardSize.width, height: Self.titleHeight - 6, alignment: .center).accessibilityAddTraits(.isHeader)
            cells.frame(width: boardSize.width, height: boardSize.height, alignment: .topLeading)
        }.frame(width: boardSize.width, height: boardSize.height + Self.titleHeight, alignment: .top)
    }

    // The grid of cells with the shared touch / Pencil / pointer input on top. The Ember sprites sit over the cells (decoration only, no hit testing) and the hit markers are redrawn above them, so a hit stays readable on a hull. Cells on this layer that read as fog (an opponent's unhit ship included).
    private var fogPoints: [GridPoint] {
        (0 ..< GRID_CONSTANTS.HEIGHT).flatMap { y in
            (0 ..< GRID_CONSTANTS.WIDTH).compactMap { x in
                let point = GridPoint(x: x, y: y, z: layer)
                return state(at: point) == .fog ? point : nil
            }
        }
    }

    private var cells: some View {
        ZStack(alignment: .topLeading) {
            // Fog of war is one board-level cloud, not a glyph per cell: soft puffs centred on fog cells bleed across the gaps and into neighbouring cells, so a fogged region reads as a continuous nebula. It sits under the cells (their fills are translucent) so glyphs, aim and highlight stay readable; a fainter wisp layer over the cells adds depth without hiding markers. Decoration only — each cell keeps its own VoiceOver "fog" label (INTE-004).
            FogCloudView(points: fogPoints, cell: cell, spacing: Self.spacing)
            VStack(spacing: Self.spacing) {
                ForEach(0 ..< GRID_CONSTANTS.HEIGHT, id: \.self) { y in
                    HStack(spacing: Self.spacing) {
                        ForEach(0 ..< GRID_CONSTANTS.WIDTH, id: \.self) { x in
                            cellView(GridPoint(x: x, y: y, z: layer))
                        }
                    }
                }
            }
            FogCloudView(points: fogPoints, cell: cell, spacing: Self.spacing, opacityScale: 0.4)
            if !hidesShips {
                ForEach(Array(ships.enumerated()), id: \.offset) { index, ship in
                    EmberShipSprite(ship: ship, rank: EmberShipSkin.ranks(of: ships)[index], layer: layer, cell: cell, spacing: Self.spacing)
                }
                hitMarkers
            }
        }
        #if !os(tvOS)
        .contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    updateAim(BoardGeometry.cell(at: value.location, cell: cell, spacing: Self.spacing, layer: layer))
                }.onEnded { value in
                    let point = BoardGeometry.cell(at: value.location, cell: cell, spacing: Self.spacing, layer: layer)
                    updateAim(nil)
                    if let point, accepts(point) { onTap?(point) }
                }).onContinuousHover { phase in
            switch phase {
            case let .active(location): updateAim(BoardGeometry.cell(at: location, cell: cell, spacing: Self.spacing, layer: layer))
            case .ended: updateAim(nil)
            }
        }
        #endif
    }

    // An X over every hit cell on this layer, drawn above the ship sprites.
    private var hitMarkers: some View {
        ForEach(0 ..< GRID_CONSTANTS.HEIGHT, id: \.self) { y in
            ForEach(0 ..< GRID_CONSTANTS.WIDTH, id: \.self) { x in
                if state(at: GridPoint(x: x, y: y, z: layer)) == .hit {
                    Image(systemName: "xmark").font(.system(size: cell * 0.6, weight: .bold)).foregroundStyle(.orange).frame(width: cell, height: cell).offset(x: CGFloat(x) * (cell + Self.spacing), y: CGFloat(y) * (cell + Self.spacing)).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
        }
    }

    private func updateAim(_ point: GridPoint?) {
        guard point != aimed else { return }
        aimed = point
        onAim?(point)
    }

    // True when a tap on `point` should be passed on.
    private func accepts(_ point: GridPoint) -> Bool {
        guard onTap != nil else { return false }
        return tapsAnyCell || state(at: point) == .fog
    }

    private func state(at point: GridPoint) -> CellState {
        guard point.isInBounds, grid.indices.contains(point.z) else { return .fog }
        let state = grid[point.z][point.y][point.x]
        return hidesShips ? state.asSeenOnEnemyGrid : state
    }

    @ViewBuilder private func cellView(_ point: GridPoint) -> some View {
        let state = state(at: point)
        let content = CellView(state: state, size: cell, highContrast: contrast == .increased, textScale: textScale, isAimed: aimed == point && accepts(point), isHighlighted: highlight.contains(point), showsShipOutline: ships.isEmpty || hidesShips).accessibilityElement(children: .ignore).accessibilityLabel(state.label(at: point))
        if accepts(point), let onTap {
            #if os(tvOS)
            Button { onTap(point) } label: { content }.buttonStyle(.plain).accessibilityHint("Fire at this cell.")
            #else
            content.accessibilityAddTraits(.isButton).accessibilityHint(tapsAnyCell ? "Double tap to place the ship here." : "Double tap to fire at this cell.").accessibilityAction { onTap(point) }
            #endif
        } else {
            content
        }
    }
}

/** One cell: a shape plus a text label for its state. */
struct CellView: View {
    let state: CellState
    let size: CGFloat
    var highContrast = false
    // Dynamic Type factor, 1 at the default text size (INTE-006).
    var textScale: CGFloat = 1
    // A finger, Pencil or pointer is aiming at this cell.
    var isAimed = false
    // The cell belongs to the ship being placed.
    var isHighlighted = false
    // False when an Ember sprite is drawn over the ship, replacing the outline.
    var showsShipOutline = true

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(isAimed ? 0.35 : 0.08))
            RoundedRectangle(cornerRadius: 2).stroke(Color.white.opacity(highContrast ? 0.9 : 0.5), lineWidth: highContrast ? 2 : 1)
            switch state {
            case .ship where showsShipOutline:
                // INTE-003: a ship is an outline shape (or its Ember sprite).
                RoundedRectangle(cornerRadius: 3).stroke(Color.cyan, lineWidth: 2).padding(size * 0.15)
            case .hit: Image(systemName: "xmark").font(.system(size: size * 0.6, weight: .bold)).foregroundStyle(.orange)
            case .miss: Image(systemName: "circle").font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(.white)
            default: EmptyView()
            }
            if isHighlighted {
                // The preview is a dashed outline plus a diamond, not a colour.
                RoundedRectangle(cornerRadius: 3).stroke(Color.yellow, style: StrokeStyle(lineWidth: 2, dash: [3, 2])).padding(size * 0.08)
                Image(systemName: "diamond").font(.system(size: size * 0.4)).foregroundStyle(.yellow)
            }
            // The text label is present for the glyph states, so colour is never the only signal. Fog has no glyph: BoardView draws it as a cloud across cell boundaries instead of the old per-cell "F".
            if state != .fog && state != .hit && state != .miss && state != .ship && !isHighlighted {
                Text(state.symbol).font(.system(size: BoardGeometry.glyphFontSize(cell: size, scale: textScale), weight: .medium, design: .monospaced)).foregroundStyle(.white.opacity(0.9))
            }
        }.frame(width: size, height: size)
    }
}

/** The fog-of-war cloud for one board layer.

    One `Canvas` for the whole 14x10 board (never a view per cell): each fog cell contributes a few soft, blurred ellipses ("puffs") wider than a cell and offset deterministically from the cell's coordinates, so neighbouring puffs overlap across the cell gaps and boundaries and the fogged area reads as one continuous cloud/nebula instead of boxed-in letters. Deterministic placement means the cloud does not shimmer or rearrange between redraws, and a cell's puffs are identical on both boards. Clipped to the board rectangle, so fog bleeds between cells but never outside the board. Pure decoration: hit testing and accessibility are off; every cell keeps its own VoiceOver label (INTE-004).
 */
struct FogCloudView: View {
    let points: [GridPoint]
    let cell: CGFloat
    let spacing: CGFloat
    // 1 for the base cloud under the cells, lower for the wisp layer over them.
    var opacityScale: Double = 1

    /** One soft ellipse of the cloud, in board coordinates. */
    struct Puff: Equatable {
        var center: CGPoint
        var size: CGSize
        var opacity: Double
    }

    static let puffsPerCell = 3

    private var boardSize: CGSize { BoardGeometry.boardSize(cell: cell, spacing: spacing) }

    var body: some View {
        Canvas { context, _ in
            // Blur is what turns hard ellipses into cloud; radius scales with the cell so the effect is the same on either Duo screen.
            context.addFilter(.blur(radius: max(2, cell * 0.22)))
            for puff in Self.puffs(for: points, cell: cell, spacing: spacing) {
                let rect = CGRect(x: puff.center.x - puff.size.width / 2, y: puff.center.y - puff.size.height / 2, width: puff.size.width, height: puff.size.height)
                context.fill(Path(ellipseIn: rect), with: .color(Color(red: 0.72, green: 0.80, blue: 0.95).opacity(puff.opacity * opacityScale)))
            }
        }.frame(width: boardSize.width, height: boardSize.height).clipShape(RoundedRectangle(cornerRadius: 4)).allowsHitTesting(false).accessibilityHidden(true)
    }

    /// The puffs for a set of fog cells. Pure and deterministic: the same cells, cell size and spacing always give the same cloud. Every puff is wider than one cell, so it always crosses a cell boundary.
    static func puffs(for points: [GridPoint], cell: CGFloat, spacing: CGFloat) -> [Puff] {
        points.flatMap { point in
            (0 ..< puffsPerCell).map { index in
                let cx = CGFloat(point.x) * (cell + spacing) + cell / 2
                let cy = CGFloat(point.y) * (cell + spacing) + cell / 2
                // Offsets up to ~half a cell from the cell centre, so puffs sit between cells as often as on them.
                let dx = (fraction(point, index, 1) - 0.5) * cell * 0.9
                let dy = (fraction(point, index, 2) - 0.5) * cell * 0.9
                return Puff(center: CGPoint(x: cx + dx, y: cy + dy), size: CGSize(width: cell * (1.3 + fraction(point, index, 3) * 0.8), height: cell * (0.9 + fraction(point, index, 4) * 0.6)), opacity: 0.14 + fraction(point, index, 5) * 0.16)
            }
        }
    }

    // A stable pseudo-random fraction in [0, 1) from the cell, puff and a salt per property — no stored state, no reshuffling between redraws.
    private static func fraction(_ point: GridPoint, _ index: Int, _ salt: UInt32) -> Double {
        var hash = UInt32(truncatingIfNeeded: point.x) &* 374_761_393
        hash &+= UInt32(truncatingIfNeeded: point.y) &* 668_265_263
        hash &+= UInt32(truncatingIfNeeded: point.z) &* 1_274_126_177
        hash &+= UInt32(truncatingIfNeeded: index) &* 97_463_463
        hash &+= salt &* 2_654_435_761
        hash ^= hash >> 13
        hash &*= 1_274_126_177
        hash ^= hash >> 16
        return Double(hash % 10_000) / 10_000
    }
}


/** The two battle boards (my fleet and the hunt grid) laid out as one centred block.

    This owns all of the geometry that used to be duplicated, with slightly different constants, in the solo and online screens: one GeometryReader, one arrangement decision with hysteresis so a rotation rearranges at most once, one cell size shared by both boards, and the pair centred in whatever space is left after the whole-point cell size leaves its few points of slack. Layout changes from rotation or resizing are never animated, and nothing is drawn until the container reports a usable size, so there is no tiny off-centre grid on the first pass after loading. The container is the safe-area-respecting space the parent gives it; this view never reaches outside it.
 */
struct BattleBoardsView: View {
    let myGrid: [[[CellState]]]
    let opponentGrid: [[[CellState]]]
    var ships: [PlacedShip] = []
    var onTap: ((GridPoint) -> Void)?
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var arrangement: BoardGeometry.Arrangement?

    private static let gap: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let current = BoardGeometry.arrangement(size: size, horizontalCompact: sizeClass == .compact, current: arrangement)
            let pane = BoardGeometry.paneSize(container: size, arrangement: current, gap: Self.gap, titleHeight: BoardView.titleHeight)
            let cell = BoardView.cellSize(fitting: pane)
            let board = BoardGeometry.boardSize(cell: cell, spacing: BoardView.spacing)
            let content = current == .sideBySide ? CGSize(width: board.width * 2 + Self.gap, height: board.height + BoardView.titleHeight) : CGSize(width: board.width, height: (board.height + BoardView.titleHeight) * 2 + Self.gap)
            let origin = BoardGeometry.centeredOrigin(container: size, content: content)
            Group {
                if current == .sideBySide {
                    HStack(alignment: .top, spacing: Self.gap) { boards(cell: cell) }
                } else {
                    VStack(alignment: .center, spacing: Self.gap) { boards(cell: cell) }
                }
            }.frame(width: content.width, height: content.height, alignment: .topLeading).offset(x: origin.x, y: origin.y).opacity(BoardGeometry.isUsable(container: size) ? 1 : 0).onChange(of: size) { _, newSize in arrangement = BoardGeometry.arrangement(size: newSize, horizontalCompact: sizeClass == .compact, current: arrangement) }
        }.transaction { transaction in transaction.animation = nil }
    }

    @ViewBuilder private func boards(cell: CGFloat) -> some View {
        BoardView(title: "My Fleet", grid: myGrid, layer: GRID_CONSTANTS.ONLY_2D, hidesShips: false, cell: cell, ships: ships)
        BoardView(title: "Hunt", grid: opponentGrid, layer: GRID_CONSTANTS.ONLY_2D, hidesShips: true, cell: cell, onTap: onTap)
    }
}
