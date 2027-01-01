//  OnlineBattleView.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  The online match screen (SOFT-003, INTE-012): place a fleet, commit to it, trade shots with the connected Game Center opponent, and see at the end whether every answer was proven honest (DECISIONS D-02).

import SwiftUI

/** OnlineBattleView shows the online match, or says there is none. */
struct OnlineBattleView: View {
    @ObservedObject private var session = GameSession.shared
    @ObservedObject private var matchmaking = MatchMaking.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let online = session.online {
                OnlineMatchContent(online: online, onLeave: leave)
            } else {
                Text(session.lastError ?? "There is no online match.").foregroundStyle(.white)
            }
        }.starryScreen().navigationTitle("Online").onDisappear { session.endOnlineMatch() }
    }

    private func leave() {
        matchmaking.leaveMatch()
        session.endOnlineMatch()
        dismiss()
    }
}

/** The content of an online match, split out so it can observe the OnlineMatch itself. */
private struct OnlineMatchContent: View {
    @ObservedObject var online: OnlineMatch
    let onLeave: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text(online.lastEvent).font(.callout).foregroundStyle(.white).multilineTextAlignment(.center).padding(.horizontal).accessibilityIdentifier("onlineEvent")

            if online.stage == .placing {
                PlacementView { online.commit(fleet: $0) }
            } else {
                BattleBoardsView(myGrid: online.game.myGrid, opponentGrid: online.game.opponentGrid, ships: online.game.myShips, onTap: online.stage == .battle && online.game.currentTurn == .me ? { online.fire(at: $0) } : nil).padding(.horizontal)
            }

            if case let .finished(result) = online.stage {
                Text(summary(of: result)).foregroundStyle(.white).multilineTextAlignment(.center)
            }

            HStack {
                if online.stage == .battle {
                    Button("Surrender", role: .destructive) { online.surrender() }.a11y(.surrender)
                }
                Button("Leave Match", role: .destructive) { onLeave() }.a11y(.leaveMatch)
            }.buttonStyle(.bordered)
        }.padding(.vertical, 8).onChange(of: online.lastEvent) { _, event in
            AccessibilityNotification.Announcement(event).post()
        }
    }

    // 2D only for release: both boards always draw layer 0; there is no layer picker. Layout and centring live in BattleBoardsView.
    // TODO: Add connection to 3D UI elements for v2027.3
    private func summary(of result: OnlineResult) -> String {
        switch result {
        case let .verified(winner): winner == .me ? "You won. The match was verified." : "You lost. The match was verified."
        case let .surrendered(winner): winner == .me ? "Your opponent surrendered." : "You surrendered."
        case let .cheatingDetected(reason): "The match was stopped. \(reason)"
        case .disconnected: "Your opponent disconnected."
        }
    }
}
