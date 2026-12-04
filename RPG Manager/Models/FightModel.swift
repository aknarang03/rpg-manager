//
//  FightModel.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/30/24.
//

import Foundation
import FirebaseAuth
import FirebaseDatabase
import FirebaseStorage

class FightModel {
    
    static let shared = FightModel()
    
    var fightObserverHandle: UInt?
    @Published var currentFights: [Fight] = []

    let storyModel = StoryModel.shared
    let storyDBRef = Database.database().reference(withPath: "Stories")
    
    func observeCurrentFights() {
        
        if let story: Story = storyModel.currentStory {
            
            print("observing fights for story: \(story.storyID)")
            
            let fightsRef = storyDBRef.child(story.storyID).child("Fights")
            
            fightObserverHandle = fightsRef.observe(.value, with: { snapshot in
                
                print("fights snapshot: \(snapshot.value ?? "No data")")
                
                var tempFights: [Fight] = []
                for child in snapshot.children {
                    if let data = child as? DataSnapshot,
                       let fight = Fight(snapshot: data) {
                        tempFights.append(fight)
                    } else {
                        print("could not append fight")
                    }
                }
                self.currentFights.removeAll()
                self.currentFights = tempFights
                print("fights in observeCurrentFights: \(self.currentFights.count)")
            })
        }
        
    }
    
    func cancelCurrentFightsObserver() {
        print("cancel current story fights observer")
        if let story: Story = storyModel.currentStory {
            if let observerHandle = fightObserverHandle {
                let fightsRef = storyDBRef.child(story.storyID).child("Fights")
                fightsRef.removeObserver(withHandle: observerHandle)
            }
        }
    }
    
    // a character died outside a fight: they're out of every live fight they're in.
    // if that leaves their team with nobody standing, the other team wins; if it was their
    // turn, the turn moves on. uses a transaction (and bumps turn) so it can't clash with a
    // turn being taken at the same moment; if the fight already ended, nothing changes.
    func endFightsAfterDeath(characterID: String, characterName: String) {

        let liveFights = currentFights.filter {
            !$0.complete && $0.includes(characterID) && !$0.isOut(characterID)
        }

        for fight in liveFights {

            let fightRef = storyDBRef.child(storyModel.currentStoryID).child("Fights").child(fight.fightID)

            fightRef.runTransactionBlock({ currentData in
                guard var value = currentData.value as? [String: Any] else {
                    return TransactionResult.success(withValue: currentData)
                }
                guard let current = Fight(dict: value), !current.complete, !current.isOut(characterID) else {
                    return TransactionResult.abort() // already over, or already out
                }
                FightModel.applyTurnResult(to: &value, fight: current, outcome: "\(characterName) died outside the fight.", newlyOut: [characterID], turnTaken: false)
                currentData.value = value
                return TransactionResult.success(withValue: currentData)
            }, andCompletionBlock: { error, committed, _ in
                if let error = error {
                    print("could not update fight \(fight.fightID) after death: \(error.localizedDescription)")
                } else if committed {
                    print("fight \(fight.fightID): \(characterName) died outside the fight")
                }
            }, withLocalEvents: false)

        }

    }

    // the shared end-of-turn bookkeeping, done inside a transaction on the fight's raw data:
    // log the outcome, mark newly out characters, and either declare the winning team or
    // hand the turn to the next character in turn order who's still standing.
    // turnTaken: the attacker just acted (false when something happened outside the fight,
    // in which case the turn only moves on if the attacker is the one who's now out).
    private static func applyTurnResult(to value: inout [String: Any], fight: Fight, outcome: String, newlyOut: [String], turnTaken: Bool) {

        var outcomes = value["outcomes"] as? [String] ?? []
        outcomes.append(outcome)
        value["outcomes"] = outcomes

        var out = fight.outIDs
        for id in newlyOut where !out.contains(id) {
            out.append(id)
        }
        value["outIDs"] = out
        value["turn"] = fight.turn + 1

        let team1Left = !fight.standing(onTeam: 1, out: out).isEmpty
        let team2Left = !fight.standing(onTeam: 2, out: out).isEmpty

        if !team1Left || !team2Left {
            // one side (or, rarely, both) has nobody left: the fight is over
            if let winningTeam = fight.winner(out: out) {
                value["winningTeam"] = winningTeam
            }
            value["complete"] = true
        } else if let attacker = fight.attackingCharacterID {
            // the turn was taken, or the attacker is now out: next one in turn order.
            // otherwise it stays the current attacker's turn
            if turnTaken || out.contains(attacker) {
                value["attackingCharacterID"] = fight.nextAttacker(after: attacker, out: out)
            }
        }

    }

    // asks firebase whether a fight still exists (used before treating a fight as deleted)
    func fightExists(fightID: String, completion: @escaping (Bool) -> Void) {
        storyDBRef.child(storyModel.currentStoryID).child("Fights").child(fightID).getData { error, snapshot in
            DispatchQueue.main.async {
                // if we can't tell (e.g. offline), assume it still exists rather than kicking everyone out
                completion(error != nil || snapshot?.exists() == true)
            }
        }
    }
    
    // delete every fight in the current story
    func deleteAllFights() {
        storyDBRef.child(storyModel.currentStoryID).child("Fights").removeValue()
    }

    func deleteFight(fightID: String) {
        let storyRef = Database.database().reference().child("Stories").child(storyModel.currentStoryID)
        let fightRef = storyRef.child("Fights").child(fightID)
        fightRef.removeValue()
    }
    
    func getOutcomeString(type: OutcomeType, attackerName: String, defenderName: String, impact: String, itemName: String) -> String {
        
        switch type {
        case .attackerAttack:
            return "\(attackerName) attacks \(defenderName) for \(impact) damage."
        case .attackerUsesItem:
            return "\(attackerName) uses \(itemName) for \(impact)."
        case .attackerPass:
            return "\(attackerName) does nothing."
        case .attackerLose:
            return "\(attackerName) loses."
        case .attackerFlee:
            return "\(attackerName) flees."
        case .defenderAvoid:
            return "\(defenderName) avoids the attack."
        case .defenderGetHit:
            return "\(defenderName) loses \(impact) HP."
        case .defenderIdle:
            return "\(defenderName) idles."
        case .defenderLose:
            return "\(defenderName) loses."
        case .defenderFlee:
            return "\(defenderName) flees."
        default:
            return "Unknown outcome."
        }
        
    }
    
    func startFight(fight: Fight) {
        let storyRef = Database.database().reference().child("Stories").child(storyModel.currentStoryID)
        let fightRef = storyRef.child("Fights").child(fight.fightID)
        fightRef.setValue(fight.toAnyObject())
    }
    
    func updateFight(fight: Fight) {
        let storyRef = Database.database().reference().child("Stories").child(storyModel.currentStoryID)
        let fightRef = storyRef.child("Fights").child(fight.fightID)
        fightRef.setValue(fight.toAnyObject())
    }
    
    // take one turn of a shared fight. this is a firebase transaction, so if two devices
    // try to take the same turn at once, only one of them succeeds.
    // newlyOut: characters who died or fled this turn. whose turn is next, and whether a
    // team has won, is worked out here from the saved fight, so every device agrees.
    // completion(true) means this device's turn was saved; false means someone else already
    // took it (or the fight ended), and nothing was changed.
    func takeTurn(fightID: String, expectedTurn: Int, actorID: String, outcome: String, newlyOut: [String] = [], completion: @escaping (Bool) -> Void) {

        let fightRef = storyDBRef.child(storyModel.currentStoryID).child("Fights").child(fightID)

        fightRef.runTransactionBlock({ currentData in

            // firebase may run this first with no local data; returning success lets it
            // retry with the real value from the server
            guard var value = currentData.value as? [String: Any] else {
                return TransactionResult.success(withValue: currentData)
            }

            // someone else already acted, or the fight is over
            guard let current = Fight(dict: value),
                  !current.complete,
                  current.turn == expectedTurn,
                  current.attackingCharacterID == actorID
            else {
                return TransactionResult.abort()
            }

            FightModel.applyTurnResult(to: &value, fight: current, outcome: outcome, newlyOut: newlyOut, turnTaken: true)

            currentData.value = value
            return TransactionResult.success(withValue: currentData)

        }, andCompletionBlock: { error, committed, _ in
            if let error = error {
                print("could not take turn: \(error.localizedDescription)")
            }
            DispatchQueue.main.async {
                completion(committed && error == nil)
            }
        }, withLocalEvents: false) // no in-between states (like the fight briefly looking empty); only the final result
        
    }
    
    // older fights have no turn order (and the oldest no shared turn state at all).
    // set it once (whoever joins first sets it; later calls change nothing).
    func initTurnStateIfMissing(fightID: String, turnOrder: [String]) {

        let fightRef = storyDBRef.child(storyModel.currentStoryID).child("Fights").child(fightID)

        fightRef.runTransactionBlock({ currentData in
            guard var value = currentData.value as? [String: Any] else {
                return TransactionResult.success(withValue: currentData)
            }
            let hasOrder = !(value["turnOrder"] as? [String] ?? []).isEmpty
            let hasAttacker = value["attackingCharacterID"] != nil
            if hasOrder && hasAttacker {
                return TransactionResult.abort() // already set up
            }
            if !hasOrder {
                value["turnOrder"] = turnOrder
            }
            if !hasAttacker {
                value["attackingCharacterID"] = turnOrder.first
            }
            value["turn"] = value["turn"] as? Int ?? 0
            currentData.value = value
            return TransactionResult.success(withValue: currentData)
        }, andCompletionBlock: nil, withLocalEvents: false)
        
    }
    
    func endFight(fightID: String) {
        
        let fightRef = storyDBRef.child(storyModel.currentStoryID).child("Fights").child(fightID)
        
        fightRef.updateChildValues(["complete": true]) { error, _ in
            if let error = error {
                print("could not update fight completion status: \(error.localizedDescription)")
            } else {
                print("updated fight complete status to true for fightID \(fightID).")
            }
        }
        
    }
    
    func getFight(for fightID: String) -> Fight? {
        return currentFights.first(where: { $0.fightID == fightID })
    }
    
}
