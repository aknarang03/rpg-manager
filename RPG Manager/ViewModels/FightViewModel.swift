//
//  FightViewModel.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/25/24.
//


import Foundation
import Combine

// fights are shared in real time: the fight in firebase is the source of truth for whose
// turn it is, the log, and whether it's over. this view model follows one fight
// (currentFightID) and every device following the same fight sees the same thing.
class FightViewModel: ObservableObject {
    
    let userModel = UserModel.shared
    let storyModel = StoryModel.shared
    let fightModel = FightModel.shared
    let itemModel = ItemModel.shared
    let characterModel = CharacterModel.shared
        
    var cancellables: Set<AnyCancellable> = []
        
    @Published var showCharacterBag: Bool = false
    @Published var itemToConsume: String = ""
    
    @Published var isWorking = false // true while this device's turn is being saved
    
    @Published var characters: [Character] = []
    
    // set by the setup pickers before a fight; set from the fight while in one
    @Published var character1ID: String
    @Published var character1Stats: Stats
    
    @Published var character2ID: String
    @Published var character2Stats: Stats
    
    @Published var attackingCharacterID: String = ""
    
    // the fight this device is following (nil when not in a fight)
    @Published var currentFightID: String? = nil
    @Published var fight: Fight = FightViewModel.emptyFight
    
    // latest turn's outcome, shown briefly on every device in the fight
    @Published var showOutcomeStr: String = ""
    @Published var showOutcome: Bool = false
    
    // shown when another device took the turn first
    @Published var turnError: String? = nil
    
    // shown on the setup screen after a fight ends
    @Published var endedMessage: String? = nil
    
    @Published var character1: Character = Character(characterID: "", creatorID: "", characterName: "", characterDescription: "", stats: Stats(health: 0, attack: 0, defense: 0, speed: 0, agility: 0, hp: 0), isPlayer: false, heldItem: "", iconURL: "", alive: false)
    @Published var character2: Character = Character(characterID: "", creatorID: "", characterName: "", characterDescription: "", stats: Stats(health: 0, attack: 0, defense: 0, speed: 0, agility: 0, hp: 0), isPlayer: false, heldItem: "", iconURL: "", alive: false)
            
    @Published var fightOngoing = false
    
    private static let emptyFight = Fight(fightID: "", userID: "", character1ID: "", character2ID: "", outcomes: nil, winner: "", complete: false)
    
    private var seenOutcomeCount: Int? = nil   // outcomes already shown, so we only pop up new ones
    private var hasSeenCurrentFight = false    // the fight has shown up in firebase at least once
    private var outcomeToken = 0               // so an old hide-timer doesn't hide a newer outcome
    
    init() {
        self.character1ID = ""
        self.character2ID = ""
        // use real stats when updating stats, but use these when calculating and showing things
        self.character1Stats = Stats(health: 0, attack: 0, defense: 0, speed: 0, agility: 0, hp: 0)
        self.character2Stats = Stats(health: 0, attack: 0, defense: 0, speed: 0, agility: 0, hp: 0)
        // need to call updateCharacters() when characters are changed, so that the two character refs are still accurate even if they are changed somewhere else in the app
        characterModel.$currentCharacters
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newChars in
                self?.characters = newChars
                self?.updateCharacters() }
            .store(in: &cancellables)
        // follow the current fight as it changes in firebase (turns taken on any device)
        fightModel.$currentFights
            .receive(on: DispatchQueue.main)
            .sink { [weak self] fights in self?.syncFight(from: fights) }
            .store(in: &cancellables)
        NotificationCenter.default.addObserver(self, selector: #selector(handleResumeFight(notification:)), name: Notification.Name("resumeFight"), object: nil)
    }
    
    // "Join Fight" in FightDetailView
    @objc private func handleResumeFight(notification: Notification) {
        if let fight = notification.object as? Fight {
            join(fightID: fight.fightID)
        }
    }
    
    // MARK: - following a fight
    
    private func syncFight(from fights: [Fight]) {
        
        guard let fightID = currentFightID else { return }
        
        guard let updated = fights.first(where: { $0.fightID == fightID }) else {
            // right after starting, the new fight may not have arrived yet.
            // if it was there before and now isn't, double-check with firebase before
            // treating it as deleted, so a brief gap in the data doesn't end the fight.
            if hasSeenCurrentFight {
                fightModel.fightExists(fightID: fightID) { [weak self] exists in
                    guard let self = self, !exists, self.currentFightID == fightID else { return }
                    self.endedMessage = "The fight was deleted."
                    self.endLocalSession()
                }
            }
            return
        }
        hasSeenCurrentFight = true
        
        apply(fight: updated)
        
        // pop up the newest outcome when a turn was taken (on this or another device)
        let count = updated.outcomes?.count ?? 0
        if let seen = seenOutcomeCount, count > seen, let last = updated.outcomes?.last {
            showLatestOutcome(last)
        }
        seenOutcomeCount = count
        
        if updated.complete {
            endedMessage = endMessage(for: updated)
            endLocalSession()
        }
        
    }
    
    private func apply(fight: Fight) {
        self.fight = fight
        character1ID = fight.character1ID
        character2ID = fight.character2ID
        attackingCharacterID = fight.attackingCharacterID ?? ""
        fightOngoing = !fight.complete
        updateCharacters()
    }
    
    private func showLatestOutcome(_ outcome: String) {
        showOutcomeStr = outcome
        showOutcome = true
        outcomeToken += 1
        let token = outcomeToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self = self, self.outcomeToken == token else { return }
            self.showOutcome = false
        }
    }
    
    private func endMessage(for fight: Fight) -> String {
        let lastOutcome = fight.outcomes?.last.map { "\($0)\n" } ?? ""
        if let winnerID = fight.winner, winnerID != "",
           let winnerName = characterModel.getCharacter(for: winnerID)?.characterName {
            return "\(lastOutcome)\(winnerName) wins!"
        }
        return "\(lastOutcome)The fight was stopped."
    }
    
    // stop following the fight on this device only
    private func endLocalSession() {
        currentFightID = nil
        hasSeenCurrentFight = false
        seenOutcomeCount = nil
        fightOngoing = false
        fight = FightViewModel.emptyFight
        attackingCharacterID = ""
        character1ID = ""
        character2ID = ""
        showOutcome = false
        showCharacterBag = false
        itemToConsume = ""
        isWorking = false
    }
    
    // MARK: - permissions
    
    // the attacking character's creator or the story's creator can take its turn
    var canAct: Bool {
        guard let attacker = characterModel.getCharacter(for: attackingCharacterID) else { return false }
        return youAreCurrentStoryCreator() || youAreCharacterCreator(character: attacker)
    }
    
    // can act for at least one of the fighters (allowed to stop the fight for everyone)
    var canControlEitherFighter: Bool {
        if youAreCurrentStoryCreator() { return true }
        return [character1ID, character2ID].contains { id in
            if let character = characterModel.getCharacter(for: id) {
                return youAreCharacterCreator(character: character)
            }
            return false
        }
    }
    
    // who we're waiting on, for the "Waiting for ..." message
    func attackerOwnerName() -> String {
        guard let attacker = characterModel.getCharacter(for: attackingCharacterID) else { return "another player" }
        return userModel.getUsername(for: attacker.creatorID) ?? "another player"
    }
    
    // MARK: - starting / joining / leaving
    
    func shouldStart() -> Bool {
        return startBlockedReason() == nil
    }

    // why the Start button is disabled, shown under it (nil = ready to start)
    func startBlockedReason() -> String? {

        if character1ID == "" || character2ID == "" {
            return "Pick two characters to fight."
        }
        if character1ID == character2ID {
            return "Pick two different characters."
        }

        for id in [character1ID, character2ID] {
            if let character = characterModel.getCharacter(for: id), !character.alive {
                return "\(character.characterName) is dead. Revive them first."
            }
        }

        // a character can only be in one live fight at a time
        for id in [character1ID, character2ID] {
            let inLiveFight = fightModel.currentFights.contains { other in
                !other.complete && (other.character1ID == id || other.character2ID == id)
            }
            if inLiveFight {
                let name = characterModel.getCharacter(for: id)?.characterName ?? "A character"
                return "\(name) is already in a live fight. Join or stop it from Fights first."
            }
        }

        return nil
    }
    
    // whoever is faster moves first
    private func firstAttackerID() -> String {
        updateCharacters()
        return character2Stats.speed > character1Stats.speed ? character2ID : character1ID
    }
    
    func startFight() {
        
        guard let uid = userModel.currentUser?.uid else { return }
        
        endedMessage = nil
        
        let newFight = Fight(fightID: idWithTimeInterval(), userID: uid, character1ID: character1ID, character2ID: character2ID, winner: "", complete: false, attackingCharacterID: firstAttackerID(), turn: 0)
        fightModel.startFight(fight: newFight) // create the fight in firebase
        
        currentFightID = newFight.fightID
        hasSeenCurrentFight = false
        seenOutcomeCount = 0
        apply(fight: newFight)
        
    }
    
    func join(fightID: String) {
        
        guard let existing = fightModel.getFight(for: fightID), !existing.complete else { return }

        // a fighter died while this fight was still live (e.g. a leftover fight):
        // don't continue it; end it with the other character as winner instead
        for id in [existing.character1ID, existing.character2ID] {
            if let fighter = characterModel.getCharacter(for: id), !fighter.alive {
                fightModel.endFightsAfterDeath(characterID: fighter.characterID, characterName: fighter.characterName)
                let winnerID = id == existing.character1ID ? existing.character2ID : existing.character1ID
                let winnerName = characterModel.getCharacter(for: winnerID)?.characterName ?? "The other character"
                endedMessage = "\(fighter.characterName) is dead, so this fight is over. \(winnerName) wins!"
                return
            }
        }

        endedMessage = nil
        
        currentFightID = fightID
        hasSeenCurrentFight = true
        seenOutcomeCount = existing.outcomes?.count ?? 0 // don't pop up turns from before we joined
        apply(fight: existing)
        
        // fights from before real-time fights have no shared turn state yet
        if existing.attackingCharacterID == nil {
            let first = firstAttackerID()
            attackingCharacterID = first
            fightModel.initTurnStateIfMissing(fightID: fightID, firstAttackerID: first)
        }
        
    }
    
    // end the fight for everyone
    func stopFight() {
        fightModel.endFight(fightID: fight.fightID)
        endedMessage = "The fight was stopped."
        endLocalSession()
    }
    
    // stop following the fight on this device; it keeps going for everyone else
    func leaveFight() {
        endLocalSession()
    }
    
    // MARK: - turns
    
    private func otherCharacterID(_ id: String) -> String {
        return id == character1ID ? character2ID : character1ID
    }
    
    // the attacking and defending characters (real stats) and their truncated stats
    private func fighters() -> (attacker: Character, attackerStats: Stats, defender: Character, defenderStats: Stats) {
        if attackingCharacterID == character2ID {
            return (character2, character2Stats, character1, character1Stats)
        }
        return (character1, character1Stats, character2, character2Stats)
    }
    
    // save a turn. the transaction makes sure it's still this character's turn; only if it
    // succeeds are the character changes written, so a turn can never be applied twice.
    private func submitTurn(outcome: String, changed: [Character], winnerID explicitWinner: String? = nil, afterCommit: (() -> Void)? = nil) {
        
        guard let fightID = currentFightID, canAct, !isWorking else { return }
        
        let actorID = attackingCharacterID
        var changed = changed
        var winnerID = explicitWinner
        
        // anyone whose hp hit 0 dies, and the other fighter wins
        for i in changed.indices where changed[i].stats.hp <= 0 {
            changed[i].stats.hp = 0
            changed[i].alive = false
            if winnerID == nil {
                winnerID = otherCharacterID(changed[i].characterID)
            }
        }
        
        isWorking = true
        turnError = nil
        
        fightModel.takeTurn(fightID: fightID, expectedTurn: fight.turn, actorID: actorID, outcome: outcome, nextAttackerID: otherCharacterID(actorID), winnerID: winnerID) { [weak self] committed in
            guard let self = self else { return }
            self.isWorking = false
            if committed {
                afterCommit?()
                for character in changed {
                    self.characterModel.updateCharacterStats(character: character)
                }
            } else {
                self.turnError = "That turn was already taken."
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                    self?.turnError = nil
                }
            }
        }
        
    }
    
    func fleeAction() {
        
        let (attackingChar, _, defendingChar, _) = fighters()
        
        let attackerOutcome = fightModel.getOutcomeString(type: OutcomeType.attackerFlee, attackerName: attackingChar.characterName, defenderName: defendingChar.characterName, impact: "", itemName: "")
        let defenderOutcome = fightModel.getOutcomeString(type: OutcomeType.defenderIdle, attackerName: attackingChar.characterName, defenderName: defendingChar.characterName, impact: "", itemName: "")
        
        // the character who didn't flee wins
        submitTurn(outcome: "\(attackerOutcome)\n\(defenderOutcome)", changed: [], winnerID: defendingChar.characterID)
        
    }
    
    func attackAction() {
        
        let (attackingChar, attackingCharStats, defendingChar, defendingCharStats) = fighters()
        var defender = defendingChar
        
        let damage = calculateDamage(attackerStats: attackingCharStats, defenderStats: defendingCharStats)
        
        let avoidChance = calcAvoidChance(attackerStats: attackingCharStats, defenderStats: defendingCharStats)
        let tryAvoid = Int.random(in: 0...100)
        
        let attackerOutcome = fightModel.getOutcomeString(type: OutcomeType.attackerAttack, attackerName: attackingChar.characterName, defenderName: defendingChar.characterName, impact: String(damage), itemName: "")
        let defenderOutcome: String
        var changed: [Character] = []
        
        if (tryAvoid < avoidChance) { // defender avoids attack
            defenderOutcome = fightModel.getOutcomeString(type: OutcomeType.defenderAvoid, attackerName: attackingChar.characterName, defenderName: defendingChar.characterName, impact: String(damage), itemName: "")
        } else { // defender is hit
            defender.stats.hp = max(defender.stats.hp - damage, 0)
            changed = [defender]
            defenderOutcome = fightModel.getOutcomeString(type: OutcomeType.defenderGetHit, attackerName: attackingChar.characterName, defenderName: defendingChar.characterName, impact: String(damage), itemName: "")
        }
        
        submitTurn(outcome: "\(attackerOutcome)\n\(defenderOutcome)", changed: changed)
        
    }
    
    // stats will be truncated right away since item is consumable; unlike with passive / equippable
    func consumeItemAction() {
        
        let (attackingChar, _, defendingChar, _) = fighters()
        let itemID = itemToConsume
        itemToConsume = ""
        
        guard let item = itemModel.getItem(for: itemID) else {
            submitTurn(outcome: "\(attackingChar.characterName) tries to use item.\n\(defendingChar.characterName) idles.", changed: [])
            return
        }
        
        let plusMinus = item.impact < 0 ? "" : "+"
        let impactStr = "\(plusMinus)\(item.impact) \(item.impactsWhat)"
        
        let attackerOutcome = fightModel.getOutcomeString(type: OutcomeType.attackerUsesItem, attackerName: attackingChar.characterName, defenderName: defendingChar.characterName, impact: impactStr, itemName: item.itemName)
        let defenderOutcome = fightModel.getOutcomeString(type: OutcomeType.defenderIdle, attackerName: attackingChar.characterName, defenderName: defendingChar.characterName, impact: impactStr, itemName: item.itemName)
        
        var changed: [Character] = []
        if !(item.impactsWhat == "none" || item.impact == 0) {
            changed = [applyStatChangesWithTruncation(characterID: attackingChar.characterID, itemID: item.itemID)]
        } else {
            print("item has no impact")
        }
        
        submitTurn(outcome: "\(attackerOutcome)\n\(defenderOutcome)", changed: changed) { [weak self] in
            // only use up the item once the turn is saved
            self?.characterModel.consumeItem(characterID: attackingChar.characterID, itemID: itemID)
        }
        
    }
    
    func passAction() {
        
        let (attackingChar, _, defendingChar, _) = fighters()
        
        let attackerOutcome = fightModel.getOutcomeString(type: OutcomeType.attackerPass, attackerName: attackingChar.characterName, defenderName: defendingChar.characterName, impact: "", itemName: "")
        let defenderOutcome = fightModel.getOutcomeString(type: OutcomeType.defenderIdle, attackerName: attackingChar.characterName, defenderName: defendingChar.characterName, impact: "", itemName: "")
        
        submitTurn(outcome: "\(attackerOutcome)\n\(defenderOutcome)", changed: [])
        
    }
    
    // MARK: - helpers
    
    func itemIdToItemName(itemID: String) -> String {
        guard let itemName = itemModel.getItemName(for: itemID) else {
            print("Item name not found for \(itemID)")
            return "nothing"
        }
        return itemName
    }
    
    func getItemType(itemID: String) -> String {
        guard let item = itemModel.getItem(for: itemID) else {
            print("Item not found for \(itemID)")
            return "unknown"
        }
        return item.type
    }
    
    func getItem(itemID: String) -> Item {
        guard let item = itemModel.getItem(for: itemID) else {
            print("Item not found for \(itemID)")
            return Item(itemID: "", creatorID: "", itemName: "", itemDescription: "", impactsWhat: "", impact: 0, type: "", iconURL: "")
        }
        return item
    }
    
    func updateCharacters () { // update references to the two selected characters, including truncated stats
        if let char1 = characters.first(where: { $0.characterID == character1ID }),
           let char2 = characters.first(where: { $0.characterID == character2ID }) {
            character1 = char1
            character2 = char2
            character1Stats = getTruncatedStats(character: char1)
            character2Stats = getTruncatedStats(character: char2)
        }
    }
    
    func calculateDamage(attackerStats: Stats, defenderStats: Stats) -> Int {
        var damage = max(0, (attackerStats.attack - defenderStats.defense) / 2)
        let randomFactor = Double.random(in: 0.8...1.2)
        damage = Int(Double(damage) * randomFactor)
        return max(damage, 1)
    }
    
    func calcAvoidChance(attackerStats: Stats, defenderStats: Stats) -> Int {
        guard attackerStats.agility + defenderStats.agility > 0 else {
            return 0
        }
        let avoidChance = Double(defenderStats.agility) / Double(attackerStats.agility + defenderStats.agility) * 0.5 * 100
        return Int(avoidChance)
    }
    
    func character1Attacking() -> Bool {
        return character1ID == attackingCharacterID
    }
    func character2Attacking() -> Bool {
        return character2ID == attackingCharacterID
    }
    
    // couldnt use the story model one because of what seems to be a synchronization issue...
    func getTruncatedStats(character: Character) -> Stats {
                
        var stats = character.stats
        
        if (character.stats.health > 100) {
            stats.health = 100
        }
        else if (character.stats.health < 0) {
            stats.health = 0
        }
    
        if (character.stats.attack > 100) {
            stats.attack = 100
        }
        else if (character.stats.attack < 0) {
            stats.attack = 0
        }
    
        if (character.stats.defense > 100) {
            stats.defense = 100
        }
        else if (character.stats.defense < 0) {
            stats.defense = 0
        }
    
        if (character.stats.speed > 100) {
            stats.speed = 100
        }
        else if (character.stats.speed < 0) {
            stats.speed = 0
        }
        
        if (character.stats.agility > 100) {
            stats.agility = 100
        }
        else if (character.stats.agility < 0) {
            stats.agility = 0
        }
    
        if (character.stats.hp > character.stats.health) {
            stats.hp = stats.health
        }
        else if (character.stats.hp < 0) {
            stats.hp = 0
        }
        
        return stats
        
    }
        
}
