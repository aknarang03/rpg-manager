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

struct Fight {
    
    var ref: DatabaseReference?
    var fightID: String
    var userID: String
    var character1ID: String
    var character2ID: String
    var outcomes: [String]?
    var winner: String?
    var complete: Bool
    // shared turn state, so every device in the fight agrees on whose turn it is
    var attackingCharacterID: String? // nil for fights created before real-time fights
    var turn: Int // goes up by 1 every action; used to make sure only one device takes each turn
    
    init (fightID: String, userID: String, character1ID: String, character2ID: String, outcomes: [String]? = nil, winner: String, complete: Bool, attackingCharacterID: String? = nil, turn: Int = 0) {
        self.ref = nil
        self.fightID = fightID
        self.userID = userID
        self.character1ID = character1ID
        self.character2ID = character2ID
        self.outcomes = outcomes
        self.winner = winner
        self.complete = complete
        self.attackingCharacterID = attackingCharacterID
        self.turn = turn
    }
    
    init? (snapshot: DataSnapshot) {
     
        guard
            let value = snapshot.value as? [String: Any],
            let fightID = value["fightID"] as? String,
            let userID = value["userID"] as? String,
            let character1ID = value["character1ID"] as? String,
            let character2ID = value["character2ID"] as? String,
            let complete = value["complete"] as? Bool
        else {
            return nil
        }
        
        let outcomes = value["outcomes"] as? [String] ?? []
        let winner = value["winner"] as? String
        let attackingCharacterID = value["attackingCharacterID"] as? String
        let turn = value["turn"] as? Int ?? 0
        
        self.ref = snapshot.ref
        self.fightID = fightID
        self.userID = userID
        self.character1ID = character1ID
        self.character2ID = character2ID
        self.outcomes = outcomes
        self.winner = winner
        self.complete = complete
        self.attackingCharacterID = attackingCharacterID
        self.turn = turn
    }
    
    func toAnyObject () -> Dictionary<String, Any> {
        
        var dict: [String: Any] = [
            "fightID": self.fightID,
            "userID": self.userID,
            "character1ID": self.character1ID,
            "character2ID": self.character2ID,
            "complete": self.complete,
            "turn": self.turn
        ]
                
        // only add bag if it's not nil
        if let outcomes = self.outcomes {
            dict["outcomes"] = outcomes
        }
        if let winner = self.winner {
            dict["winner"] = winner
        }
        if let attackingCharacterID = self.attackingCharacterID {
            dict["attackingCharacterID"] = attackingCharacterID
        }
        
        return dict
        
    }
    
}
