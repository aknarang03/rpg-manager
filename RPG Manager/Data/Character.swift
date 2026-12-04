//
//  Character.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/18/24.
//

import Foundation
import Firebase
import FirebaseDatabase

struct Character {
    
    var ref: DatabaseReference?
    var characterID: String
    var creatorID: String
    var characterName: String
    var characterDescription: String
    var stats: Stats
    var bag: [String: Int]? // id : quantity
    var isPlayer: Bool
    var heldItem: String?
    var iconURL: String?
    var alive: Bool
    var intelligence: String? // NPCs only: an NPCIntelligence raw value (nil = normal)
    
    init (characterID: String, creatorID: String, characterName: String, characterDescription: String, stats: Stats, bag: [String: Int]? = nil, isPlayer: Bool, heldItem: String, iconURL: String, alive: Bool, intelligence: String? = nil) {
        self.ref = nil
        self.characterID = characterID
        self.creatorID = creatorID
        self.characterName = characterName
        self.characterDescription = characterDescription
        self.stats = stats
        self.bag = bag
        self.isPlayer = isPlayer
        self.heldItem = heldItem
        self.iconURL = iconURL
        self.alive = alive
        self.intelligence = intelligence
    }
    
    init? (snapshot: DataSnapshot) {
     
        guard
            let value = snapshot.value as? [String: Any],
            let characterID = value["characterID"] as? String,
            let creatorID = value["creatorID"] as? String,
            let characterName = value["characterName"] as? String,
            let characterDescription = value["characterDescription"] as? String,
            let statsDict = value["stats"] as? [String: Int],
            let health = statsDict["health"],
            let attack = statsDict["attack"],
            let defense = statsDict["defense"],
            let speed = statsDict["speed"],
            let agility = statsDict["agility"],
            let hp = statsDict["hp"],
            let isPlayer = value["isPlayer"] as? Bool,
            let alive = value["alive"] as? Bool
        else {
            return nil
        }
        
        let bag = value["bag"] as? [String: Int] ?? [:]
        let heldItem = value["heldItem"] as? String
        let iconURL = value["iconURL"] as? String
        
        self.ref = snapshot.ref
        self.characterID = characterID
        self.creatorID = creatorID
        self.characterName = characterName
        self.characterDescription = characterDescription
        self.stats = Stats(health: health, attack: attack, defense: defense, speed: speed, agility: agility, hp: hp)
        self.bag = bag
        self.isPlayer = isPlayer
        self.heldItem = heldItem
        self.iconURL = iconURL
        self.alive = alive
        self.intelligence = value["intelligence"] as? String
    }

    // how clever this NPC is in fights; anything missing or unknown counts as normal
    var npcIntelligence: NPCIntelligence {
        NPCIntelligence(rawValue: intelligence ?? "") ?? .normal
    }
    
    func toAnyObject () -> Dictionary<String, Any> {
        
        var dict: [String: Any] = [
    
            "characterID": self.characterID,
            "creatorID": self.creatorID,
            "characterName": self.characterName,
            "characterDescription": self.characterDescription,
            "stats": [
                "health": self.stats.health,
                "attack": self.stats.attack,
                "defense": self.stats.defense,
                "speed": self.stats.speed,
                "agility": self.stats.agility,
                "hp": self.stats.hp
            ],
            "isPlayer": self.isPlayer,
            "alive": self.alive
        ]
                
        // only add bag if it's not nil
        if let bag = self.bag {
            dict["bag"] = bag
        }
        if let heldItem = self.heldItem {
            dict["heldItem"] = heldItem
        }
        if let iconURL = self.iconURL {
            dict["iconURL"] = iconURL
        }
        if let intelligence = self.intelligence {
            dict["intelligence"] = intelligence
        }
        
        return dict
        
    }
    
}

struct Stats {
    var health: Int
    var attack: Int
    var defense: Int
    var speed: Int
    var agility: Int
    var hp: Int
}
