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
    
    // a character died outside a fight: end every live fight they're in, with the other
    // fighter as winner. uses a transaction (and bumps turn) so it can't clash with a turn
    // being taken at the same moment; if the fight already ended, nothing changes.
    func endFightsAfterDeath(characterID: String, characterName: String) {

        let liveFights = currentFights.filter {
            !$0.complete && ($0.character1ID == characterID || $0.character2ID == characterID)
        }

        for fight in liveFights {

            let winnerID = fight.character1ID == characterID ? fight.character2ID : fight.character1ID
            let fightRef = storyDBRef.child(storyModel.currentStoryID).child("Fights").child(fight.fightID)

            fightRef.runTransactionBlock({ currentData in
                guard var value = currentData.value as? [String: Any] else {
                    return TransactionResult.success(withValue: currentData)
                }
                if value["complete"] as? Bool ?? false {
                    return TransactionResult.abort() // already over
                }
                var outcomes = value["outcomes"] as? [String] ?? []
                outcomes.append("\(characterName) died outside the fight.")
                value["outcomes"] = outcomes
                value["winner"] = winnerID
                value["complete"] = true
                value["turn"] = (value["turn"] as? Int ?? 0) + 1
                currentData.value = value
                return TransactionResult.success(withValue: currentData)
            }, andCompletionBlock: { error, committed, _ in
                if let error = error {
                    print("could not end fight \(fight.fightID) after death: \(error.localizedDescription)")
                } else if committed {
                    print("ended fight \(fight.fightID): \(characterName) died outside the fight")
                }
            }, withLocalEvents: false)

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
    // completion(true) means this device's turn was saved; false means someone else already
    // took it (or the fight ended), and nothing was changed.
    func takeTurn(fightID: String, expectedTurn: Int, actorID: String, outcome: String, nextAttackerID: String, winnerID: String? = nil, completion: @escaping (Bool) -> Void) {
        
        let fightRef = storyDBRef.child(storyModel.currentStoryID).child("Fights").child(fightID)
        
        fightRef.runTransactionBlock({ currentData in
            
            // firebase may run this first with no local data; returning success lets it
            // retry with the real value from the server
            guard var value = currentData.value as? [String: Any] else {
                return TransactionResult.success(withValue: currentData)
            }
            
            let complete = value["complete"] as? Bool ?? false
            let turn = value["turn"] as? Int ?? 0
            let attacker = value["attackingCharacterID"] as? String
            
            // someone else already acted, or the fight is over
            if complete || turn != expectedTurn || attacker != actorID {
                return TransactionResult.abort()
            }
            
            var outcomes = value["outcomes"] as? [String] ?? []
            outcomes.append(outcome)
            value["outcomes"] = outcomes
            value["attackingCharacterID"] = nextAttackerID
            value["turn"] = turn + 1
            
            if let winnerID = winnerID {
                value["winner"] = winnerID
                value["complete"] = true
            }
            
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
    
    // fights created before real-time fights have no shared turn state.
    // set it once (whoever joins first sets it; later calls change nothing).
    func initTurnStateIfMissing(fightID: String, firstAttackerID: String) {
        
        let fightRef = storyDBRef.child(storyModel.currentStoryID).child("Fights").child(fightID)
        
        fightRef.runTransactionBlock({ currentData in
            guard var value = currentData.value as? [String: Any] else {
                return TransactionResult.success(withValue: currentData)
            }
            if value["attackingCharacterID"] != nil {
                return TransactionResult.abort() // already set up
            }
            value["attackingCharacterID"] = firstAttackerID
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
