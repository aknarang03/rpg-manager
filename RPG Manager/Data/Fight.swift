//
//  Fight.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/25/24.
//

import Foundation
import Firebase
import FirebaseDatabase

enum OutcomeType: String, CaseIterable {

    // attacker actions
    case attackerAttack = "attack" // {attacker} attacks {defender} for {damage} damage.
    case attackerUsesItem = "uses item" // {attacker} uses {consumable item name} for {+ or -}{imapct amt} {impact}.
    case attackerPass = "pass" // {attacker} idles.
    case attackerLose = "attacker lose" // {attacker} loses.
    case attackerFlee = "attacker flee" // {attacker} flees.

    // defender actions
    case defenderAvoid = "avoid" // {defender} avoids attack.
    case defenderGetHit = "get hit" // {defender} is hit. Loses {damage} HP.
    case defenderIdle = "idle" // {defender} idles. (THIS IS WHEN ATTACKER DOESNT DO SOMETHING THAT IMPACTS DEFENDER)
    case defenderLose = "defender lose" // {defender} loses.
    case defenderFlee = "defender flee" // {defender} flees.

}

// a fight between two teams of 1-4 characters each
struct Fight {

    static let maxTeamSize = 4

    var ref: DatabaseReference?
    var fightID: String
    var userID: String
    var team1: [String] // character IDs
    var team2: [String]
    // everyone in the fight, fastest first. turns go down this list and wrap around,
    // skipping anyone who is out
    var turnOrder: [String]
    // characters who died or fled during this fight; they don't take turns anymore
    var outIDs: [String]
    var outcomes: [String]?
    var winningTeam: Int? // 1 or 2. nil = no winner (stopped, or still going)
    var complete: Bool
    // shared turn state, so every device in the fight agrees on whose turn it is
    var attackingCharacterID: String? // nil for fights created before real-time fights
    var turn: Int // goes up by 1 every action; used to make sure only one device takes each turn

    init(fightID: String, userID: String, team1: [String], team2: [String], turnOrder: [String], outIDs: [String] = [], outcomes: [String]? = nil, winningTeam: Int? = nil, complete: Bool, attackingCharacterID: String? = nil, turn: Int = 0) {
        self.ref = nil
        self.fightID = fightID
        self.userID = userID
        self.team1 = team1
        self.team2 = team2
        self.turnOrder = turnOrder
        self.outIDs = outIDs
        self.outcomes = outcomes
        self.winningTeam = winningTeam
        self.complete = complete
        self.attackingCharacterID = attackingCharacterID
        self.turn = turn
    }

    init? (snapshot: DataSnapshot) {
        guard let value = snapshot.value as? [String: Any] else { return nil }
        self.init(dict: value)
        self.ref = snapshot.ref
    }

    // also used inside transactions, which hand us the raw dictionary
    init? (dict value: [String: Any]) {

        guard
            let fightID = value["fightID"] as? String,
            let userID = value["userID"] as? String,
            let complete = value["complete"] as? Bool
        else {
            return nil
        }

        // fights from before teams stored one character per side
        var team1 = value["team1"] as? [String] ?? []
        var team2 = value["team2"] as? [String] ?? []
        if team1.isEmpty, let character1ID = value["character1ID"] as? String { team1 = [character1ID] }
        if team2.isEmpty, let character2ID = value["character2ID"] as? String { team2 = [character2ID] }
        guard !team1.isEmpty, !team2.isEmpty else { return nil }

        // old fights stored the winning character instead of the winning team
        var winningTeam = value["winningTeam"] as? Int
        if winningTeam == nil, let winner = value["winner"] as? String, winner != "" {
            winningTeam = team1.contains(winner) ? 1 : 2
        }

        self.ref = nil
        self.fightID = fightID
        self.userID = userID
        self.team1 = team1
        self.team2 = team2
        self.turnOrder = value["turnOrder"] as? [String] ?? []
        self.outIDs = value["outIDs"] as? [String] ?? []
        self.outcomes = value["outcomes"] as? [String] ?? []
        self.winningTeam = winningTeam
        self.complete = complete
        self.attackingCharacterID = value["attackingCharacterID"] as? String
        self.turn = value["turn"] as? Int ?? 0
    }

    func toAnyObject () -> Dictionary<String, Any> {

        var dict: [String: Any] = [
            "fightID": self.fightID,
            "userID": self.userID,
            "team1": self.team1,
            "team2": self.team2,
            "turnOrder": self.turnOrder,
            "outIDs": self.outIDs,
            "complete": self.complete,
            "turn": self.turn
        ]

        if let outcomes = self.outcomes {
            dict["outcomes"] = outcomes
        }
        if let winningTeam = self.winningTeam {
            dict["winningTeam"] = winningTeam
        }
        if let attackingCharacterID = self.attackingCharacterID {
            dict["attackingCharacterID"] = attackingCharacterID
        }

        return dict

    }

    // MARK: - teams

    var allFighters: [String] {
        team1 + team2
    }

    func includes(_ characterID: String) -> Bool {
        allFighters.contains(characterID)
    }

    // 1 or 2 (nil if they're not in this fight)
    func team(of characterID: String) -> Int? {
        if team1.contains(characterID) { return 1 }
        if team2.contains(characterID) { return 2 }
        return nil
    }

    func members(ofTeam team: Int) -> [String] {
        team == 1 ? team1 : team2
    }

    func isOut(_ characterID: String) -> Bool {
        outIDs.contains(characterID)
    }

    // still fighting on that team
    func standing(onTeam team: Int, out: [String]? = nil) -> [String] {
        let out = out ?? outIDs
        return members(ofTeam: team).filter { !out.contains($0) }
    }

    // the team that won, once everyone on the other team is out (nil while both have someone)
    func winner(out: [String]) -> Int? {
        let team1Left = !standing(onTeam: 1, out: out).isEmpty
        let team2Left = !standing(onTeam: 2, out: out).isEmpty
        if team1Left && !team2Left { return 1 }
        if team2Left && !team1Left { return 2 }
        return nil
    }

    // whose turn comes after this character: the next one in turn order who isn't out
    func nextAttacker(after characterID: String, out: [String]) -> String? {
        guard !turnOrder.isEmpty else { return nil }
        let start = turnOrder.firstIndex(of: characterID) ?? -1
        for step in 1...turnOrder.count {
            let candidate = turnOrder[(start + step + turnOrder.count) % turnOrder.count]
            if !out.contains(candidate) {
                return candidate
            }
        }
        return nil
    }

}
