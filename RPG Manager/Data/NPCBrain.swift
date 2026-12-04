//
//  NPCBrain.swift
//  RPG Manager
//

import Foundation

// how clever an NPC is in fights. picked when the NPC is created (normal if not picked)
enum NPCIntelligence: String, CaseIterable {
    case dumb = "dumb"
    case normal = "normal"
    case smart = "smart"
    case verySmart = "very smart"

    var label: String {
        switch self {
        case .dumb: return "Dumb"
        case .normal: return "Normal"
        case .smart: return "Smart"
        case .verySmart: return "Very Smart"
        }
    }
}

// what an NPC decides to do on its turn
enum NPCMove: Equatable {
    case attack(targetID: String)
    case useItem(itemID: String, targetID: String)
    case pass
    case flee
}

// a fighter as the NPC sees them: who they are and their (capped) stats
struct NPCFighterInfo {
    let id: String
    let stats: Stats

    // how much of their health is left, 0...1
    var hpFraction: Double {
        stats.health > 0 ? Double(stats.hp) / Double(stats.health) : 0
    }
}

// decides NPC turns. only looks at the fight; doesn't change anything itself
struct NPCBrain {

    let intelligence: NPCIntelligence
    let me: NPCFighterInfo
    let allies: [NPCFighterInfo]   // still standing on my team, including me
    let enemies: [NPCFighterInfo]  // still standing on the other team
    let healingItems: [Item]       // consumables in my bag that add hp

    func decide() -> NPCMove {

        guard !enemies.isEmpty else { return .pass }

        switch intelligence {

        case .dumb:
            // mostly swings at someone random, sometimes just stands there
            if Int.random(in: 0..<4) == 0 {
                return .pass
            }
            return .attack(targetID: enemies.randomElement()!.id)

        case .normal:
            // heals itself when low, otherwise attacks someone random
            if me.hpFraction <= 0.3, let item = biggestHeal() {
                return .useItem(itemID: item.itemID, targetID: me.id)
            }
            return .attack(targetID: enemies.randomElement()!.id)

        case .smart:
            // heals whoever on the team is lowest, otherwise picks off the weakest enemy
            if let hurt = lowestAlly(atOrBelow: 0.35), let item = biggestHeal() {
                return .useItem(itemID: item.itemID, targetID: hurt.id)
            }
            let weakest = enemies.min { $0.stats.hp < $1.stats.hp }!
            return .attack(targetID: weakest.id)

        case .verySmart:
            return verySmartMove()

        }

    }

    private func verySmartMove() -> NPCMove {

        // last one standing, nearly dead and nothing to heal with: run instead of dying
        if allies.count == 1, me.hpFraction <= 0.15, healingItems.isEmpty {
            return .flee
        }

        // heal a teammate (or self) early, with the item that wastes the least
        if let hurt = lowestAlly(atOrBelow: 0.5), let item = bestFittingHeal(for: hurt) {
            return .useItem(itemID: item.itemID, targetID: hurt.id)
        }

        // finish off anyone it can knock out this turn, the most dangerous first
        let knockouts = enemies.filter { expectedDamage(to: $0) >= $0.stats.hp }
        if let target = knockouts.max(by: { $0.stats.attack < $1.stats.attack }) {
            return .attack(targetID: target.id)
        }

        // otherwise whoever it can take down in the fewest hits (counting dodges);
        // ties go to the one that hits hardest
        let target = enemies.min { a, b in
            let turnsA = turnsToKnockOut(a)
            let turnsB = turnsToKnockOut(b)
            return turnsA != turnsB ? turnsA < turnsB : a.stats.attack > b.stats.attack
        }!
        return .attack(targetID: target.id)

    }

    // MARK: - helpers

    private func lowestAlly(atOrBelow fraction: Double) -> NPCFighterInfo? {
        allies
            .filter { $0.hpFraction <= fraction }
            .min { $0.hpFraction < $1.hpFraction }
    }

    private func biggestHeal() -> Item? {
        healingItems.max { $0.impact < $1.impact }
    }

    // the heal closest to what they're missing (a smaller heal that covers it beats a huge one)
    private func bestFittingHeal(for ally: NPCFighterInfo) -> Item? {
        let missing = ally.stats.health - ally.stats.hp
        let covering = healingItems.filter { $0.impact >= missing }
        if let smallestCovering = covering.min(by: { $0.impact < $1.impact }) {
            return smallestCovering
        }
        return biggestHeal()
    }

    // same formula as a real attack, without the random part
    private func expectedDamage(to enemy: NPCFighterInfo) -> Int {
        max((me.stats.attack - enemy.stats.defense) / 2, 1)
    }

    private func hitChance(on enemy: NPCFighterInfo) -> Double {
        let total = me.stats.agility + enemy.stats.agility
        guard total > 0 else { return 1 }
        let avoid = Double(enemy.stats.agility) / Double(total) * 0.5
        return 1 - avoid
    }

    private func turnsToKnockOut(_ enemy: NPCFighterInfo) -> Double {
        let perTurn = Double(expectedDamage(to: enemy)) * hitChance(on: enemy)
        return perTurn > 0 ? Double(enemy.stats.hp) / perTurn : .infinity
    }

}
