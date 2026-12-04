//
//  FightViewModel.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/25/24.
//


import Foundation
import Combine

// fights are shared in real time: the fight in firebase is the source of truth for whose
// turn it is, who's out, the log, and whether it's over. this view model follows one fight
// (currentFightID) and every device following the same fight sees the same thing.
// a fight is two teams of 1-4 characters. turns go in speed order (fastest first),
// and you can only attack the other team.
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

    // set on the setup screen before a fight; set from the fight while in one
    @Published var team1IDs: [String] = []
    @Published var team2IDs: [String] = []

    @Published var attackingCharacterID: String = ""

    // who the attacker has picked: an enemy to attack, and who to use an item on (self or a teammate)
    @Published var attackTargetID: String? = nil
    @Published var itemTargetID: String? = nil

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

    @Published var fightOngoing = false

    private static let emptyFight = Fight(fightID: "", userID: "", team1: [], team2: [], turnOrder: [], complete: false)

    private var seenOutcomeCount: Int? = nil   // outcomes already shown, so we only pop up new ones
    private var hasSeenCurrentFight = false    // the fight has shown up in firebase at least once
    private var outcomeToken = 0               // so an old hide-timer doesn't hide a newer outcome

    init() {
        characterModel.$currentCharacters
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newChars in self?.characters = newChars }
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
        let turnChanged = fight.attackingCharacterID != self.fight.attackingCharacterID || fight.turn != self.fight.turn
        self.fight = fight
        team1IDs = fight.team1
        team2IDs = fight.team2
        attackingCharacterID = fight.attackingCharacterID ?? ""
        fightOngoing = !fight.complete
        if turnChanged {
            // new turn: nothing picked yet (items default to the attacker themself)
            attackTargetID = nil
            itemTargetID = nil
            showCharacterBag = false
            itemToConsume = ""
            scheduleNPCTurnIfNeeded()
        }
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
        if let winningTeam = fight.winningTeam {
            let names = teamNames(fight.members(ofTeam: winningTeam))
            let verb = fight.members(ofTeam: winningTeam).count == 1 ? "wins" : "win"
            return "\(lastOutcome)\(names) \(verb)!"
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
        attackTargetID = nil
        itemTargetID = nil
        team1IDs = []
        team2IDs = []
        showOutcome = false
        showCharacterBag = false
        itemToConsume = ""
        isWorking = false
    }

    // MARK: - characters in the fight

    func character(_ id: String) -> Character? {
        characters.first(where: { $0.characterID == id })
    }

    // stats used for fight math and display (capped at 0-100)
    func stats(_ id: String) -> Stats {
        guard let character = character(id) else {
            return Stats(health: 0, attack: 0, defense: 0, speed: 0, agility: 0, hp: 0)
        }
        return getTruncatedStats(character: character)
    }

    var attacker: Character? {
        character(attackingCharacterID)
    }

    var attackerTeam: Int? {
        fight.team(of: attackingCharacterID)
    }

    func isOut(_ id: String) -> Bool {
        fight.isOut(id)
    }

    // enemies the attacker can still hit
    var targetableEnemies: [String] {
        guard let team = attackerTeam else { return [] }
        return fight.standing(onTeam: team == 1 ? 2 : 1)
    }

    // the attacker and their teammates still standing (who an item can be used on)
    var targetableAllies: [String] {
        guard let team = attackerTeam else { return [] }
        return fight.standing(onTeam: team)
    }

    // who an attack would hit: the picked enemy, or the only one left
    var effectiveAttackTarget: String? {
        if let picked = attackTargetID, targetableEnemies.contains(picked) {
            return picked
        }
        return targetableEnemies.count == 1 ? targetableEnemies.first : nil
    }

    // who an item would be used on: the picked teammate, or the attacker themself
    var effectiveItemTarget: String {
        if let picked = itemTargetID, targetableAllies.contains(picked) {
            return picked
        }
        return attackingCharacterID
    }

    // tapping a fighter on the fight screen: an enemy becomes the attack target,
    // a teammate (or yourself) becomes the item target
    func selectFighter(_ id: String) {
        guard canAct else { return }
        if targetableEnemies.contains(id) {
            attackTargetID = id
        } else if targetableAllies.contains(id) {
            itemTargetID = id
        }
    }

    func teamNames(_ ids: [String]) -> String {
        let names = ids.map { character($0)?.characterName ?? "Unknown" }
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return "\(names[0]) & \(names[1])"
        default: return names.dropLast().joined(separator: ", ") + " & " + names.last!
        }
    }

    // MARK: - permissions

    // NPCs always take their own turns
    var attackerIsNPC: Bool {
        attacker.map { !$0.isPlayer } ?? false
    }
    
    // the attacking character's creator or the story's creator can take its turn
    // (nobody can for an NPC)
    var canAct: Bool {
        guard let attacker = attacker, !attackerIsNPC else { return false }
        return youAreCurrentStoryCreator() || youAreCharacterCreator(character: attacker)
    }

    // can act for at least one of the fighters (allowed to stop the fight for everyone)
    var canControlEitherFighter: Bool {
        if youAreCurrentStoryCreator() { return true }
        return fight.allFighters.contains { id in
            if let character = character(id) {
                return youAreCharacterCreator(character: character)
            }
            return false
        }
    }

    // who we're waiting on, for the "Waiting for ..." message
    func attackerOwnerName() -> String {
        guard let attacker = attacker else { return "another player" }
        return userModel.getUsername(for: attacker.creatorID) ?? "another player"
    }

    // MARK: - setting up teams

    func teamIDs(_ team: Int) -> [String] {
        team == 1 ? team1IDs : team2IDs
    }

    // characters that aren't on either team yet
    var unpickedCharacters: [Character] {
        characters.filter { !team1IDs.contains($0.characterID) && !team2IDs.contains($0.characterID) }
    }

    func addToTeam(_ team: Int, characterID: String) {
        guard teamIDs(team).count < Fight.maxTeamSize,
              !team1IDs.contains(characterID), !team2IDs.contains(characterID) else { return }
        if team == 1 {
            team1IDs.append(characterID)
        } else {
            team2IDs.append(characterID)
        }
    }

    func removeFromTeam(_ team: Int, characterID: String) {
        if team == 1 {
            team1IDs.removeAll { $0 == characterID }
        } else {
            team2IDs.removeAll { $0 == characterID }
        }
    }

    // MARK: - starting / joining / leaving

    func shouldStart() -> Bool {
        return startBlockedReason() == nil
    }

    // why the Start button is disabled, shown under it (nil = ready to start)
    func startBlockedReason() -> String? {

        if team1IDs.isEmpty || team2IDs.isEmpty {
            return "Add at least one character to each team."
        }

        let everyone = team1IDs + team2IDs

        for id in everyone {
            if let character = character(id), !character.alive {
                return "\(character.characterName) is dead. Revive them first."
            }
        }

        // a character can only be in one live fight at a time
        for id in everyone {
            let inLiveFight = fightModel.currentFights.contains { other in
                !other.complete && other.includes(id) && !other.isOut(id)
            }
            if inLiveFight {
                let name = character(id)?.characterName ?? "A character"
                return "\(name) is already in a live fight. Join or stop it from Fights first."
            }
        }

        return nil
    }

    // everyone, fastest first. ties: team 1 before team 2, then the order they were added
    private func makeTurnOrder(team1: [String], team2: [String]) -> [String] {
        let everyone = team1 + team2
        return everyone.enumerated()
            .sorted { a, b in
                let speedA = stats(a.element).speed
                let speedB = stats(b.element).speed
                return speedA != speedB ? speedA > speedB : a.offset < b.offset
            }
            .map { $0.element }
    }

    func startFight() {

        guard let uid = userModel.currentUser?.uid, shouldStart() else { return }

        endedMessage = nil

        let order = makeTurnOrder(team1: team1IDs, team2: team2IDs)
        let newFight = Fight(fightID: idWithTimeInterval(), userID: uid, team1: team1IDs, team2: team2IDs, turnOrder: order, complete: false, attackingCharacterID: order.first, turn: 0)
        fightModel.startFight(fight: newFight) // create the fight in firebase

        currentFightID = newFight.fightID
        hasSeenCurrentFight = false
        seenOutcomeCount = 0
        fight = FightViewModel.emptyFight
        apply(fight: newFight)

    }

    func join(fightID: String) {

        guard let existing = fightModel.getFight(for: fightID), !existing.complete else { return }

        endedMessage = nil

        // a fighter died while this fight was live (e.g. a leftover fight) but isn't marked
        // out yet: mark them out now. if that leaves a team empty, the fight ends, and
        // following it below shows who won.
        for id in existing.allFighters where !existing.isOut(id) {
            if let fighter = character(id), !fighter.alive {
                fightModel.endFightsAfterDeath(characterID: fighter.characterID, characterName: fighter.characterName)
            }
        }

        currentFightID = fightID
        hasSeenCurrentFight = true
        seenOutcomeCount = existing.outcomes?.count ?? 0 // don't pop up turns from before we joined
        fight = FightViewModel.emptyFight
        apply(fight: existing)

        // older fights have no turn order (or no shared turn state at all) yet
        if existing.turnOrder.isEmpty || existing.attackingCharacterID == nil {
            let order = makeTurnOrder(team1: existing.team1, team2: existing.team2)
            if existing.attackingCharacterID == nil {
                attackingCharacterID = order.first ?? ""
            }
            fightModel.initTurnStateIfMissing(fightID: fightID, turnOrder: order)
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

    // save a turn. the transaction makes sure it's still this character's turn; only if it
    // succeeds are the character changes written, so a turn can never be applied twice.
    // changed: characters whose stats changed. anyone whose hp hits 0 dies and is out.
    // alsoOut: anyone else leaving the fight this turn (fleeing).
    // byNPC: an NPC is taking its own turn (no person needs permission)
    private func submitTurn(outcome: String, changed: [Character], alsoOut: [String] = [], byNPC: Bool = false, afterCommit: (() -> Void)? = nil) {
        
        guard let fightID = currentFightID, canAct || byNPC, !isWorking else { return }

        let actorID = attackingCharacterID
        var changed = changed
        var newlyOut = alsoOut

        for i in changed.indices where changed[i].stats.hp <= 0 {
            changed[i].stats.hp = 0
            changed[i].alive = false
            newlyOut.append(changed[i].characterID)
        }

        isWorking = true
        turnError = nil

        fightModel.takeTurn(fightID: fightID, expectedTurn: fight.turn, actorID: actorID, outcome: outcome, newlyOut: newlyOut) { [weak self] committed in
            guard let self = self else { return }
            self.isWorking = false
            if committed {
                afterCommit?()
                for character in changed {
                    self.characterModel.updateCharacterStats(character: character)
                }
            } else if !byNPC {
                // (for NPCs this just means another device ran the same NPC turn first)
                self.turnError = "That turn was already taken."
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                    self?.turnError = nil
                }
            }
        }

    }

    // MARK: buttons (a person's turn)
    
    func fleeAction() {
        performFlee()
    }
    
    func attackAction() {
        guard let targetID = effectiveAttackTarget else { return }
        performAttack(on: targetID)
    }
    
    func consumeItemAction() {
        let itemID = itemToConsume
        itemToConsume = ""
        performUseItem(itemID: itemID, on: effectiveItemTarget)
    }
    
    func passAction() {
        performPass()
    }
    
    // MARK: moves (used by the buttons above and by NPCs)
    
    // the attacker leaves the fight; their teammates keep going
    private func performFlee(byNPC: Bool = false) {
        guard let attacker = attacker else { return }
        let outcome = fightModel.getOutcomeString(type: OutcomeType.attackerFlee, attackerName: attacker.characterName, defenderName: "", impact: "", itemName: "")
        submitTurn(outcome: outcome, changed: [], alsoOut: [attacker.characterID], byNPC: byNPC)
    }
    
    private func performAttack(on targetID: String, byNPC: Bool = false) {
        
        guard let attacker = attacker,
              targetableEnemies.contains(targetID),
              var defender = character(targetID) else { return }

        let attackerStats = stats(attacker.characterID)
        let defenderStats = stats(targetID)

        let damage = calculateDamage(attackerStats: attackerStats, defenderStats: defenderStats)

        let avoidChance = calcAvoidChance(attackerStats: attackerStats, defenderStats: defenderStats)
        let tryAvoid = Int.random(in: 0...100)

        let attackerOutcome = fightModel.getOutcomeString(type: OutcomeType.attackerAttack, attackerName: attacker.characterName, defenderName: defender.characterName, impact: String(damage), itemName: "")
        let defenderOutcome: String
        var changed: [Character] = []

        if (tryAvoid < avoidChance) { // defender avoids attack
            defenderOutcome = fightModel.getOutcomeString(type: OutcomeType.defenderAvoid, attackerName: attacker.characterName, defenderName: defender.characterName, impact: String(damage), itemName: "")
        } else { // defender is hit
            defender.stats.hp = max(defender.stats.hp - damage, 0)
            changed = [defender]
            defenderOutcome = fightModel.getOutcomeString(type: OutcomeType.defenderGetHit, attackerName: attacker.characterName, defenderName: defender.characterName, impact: String(damage), itemName: "")
        }

        submitTurn(outcome: "\(attackerOutcome)\n\(defenderOutcome)", changed: changed, byNPC: byNPC)
        
    }
    
    // use a consumable from the attacker's bag on themself or a teammate.
    // stats will be truncated right away since item is consumable; unlike with passive / equippable
    private func performUseItem(itemID: String, on targetID: String, byNPC: Bool = false) {
        
        guard let attacker = attacker, targetableAllies.contains(targetID) else { return }
        let targetName = character(targetID)?.characterName ?? "Unknown"

        guard let item = itemModel.getItem(for: itemID) else {
            submitTurn(outcome: "\(attacker.characterName) tries to use an item.", changed: [], byNPC: byNPC)
            return
        }

        let plusMinus = item.impact < 0 ? "" : "+"
        let impactStr = "\(plusMinus)\(item.impact) \(item.impactsWhat)"

        let outcome: String
        if targetID == attacker.characterID {
            outcome = fightModel.getOutcomeString(type: OutcomeType.attackerUsesItem, attackerName: attacker.characterName, defenderName: "", impact: impactStr, itemName: item.itemName)
        } else {
            outcome = "\(attacker.characterName) uses \(item.itemName) on \(targetName) for \(impactStr)."
        }

        var changed: [Character] = []
        if !(item.impactsWhat == "none" || item.impact == 0) {
            changed = [applyStatChangesWithTruncation(characterID: targetID, itemID: item.itemID)]
        } else {
            print("item has no impact")
        }

        submitTurn(outcome: outcome, changed: changed, byNPC: byNPC) { [weak self] in
            // only use up the item once the turn is saved. it comes out of the attacker's bag
            self?.characterModel.consumeItem(characterID: attacker.characterID, itemID: itemID)
        }

    }

    private func performPass(byNPC: Bool = false) {
        guard let attacker = attacker else { return }
        let outcome = fightModel.getOutcomeString(type: OutcomeType.attackerPass, attackerName: attacker.characterName, defenderName: "", impact: "", itemName: "")
        submitTurn(outcome: outcome, changed: [], byNPC: byNPC)
    }
    
    // MARK: - NPC turns
    
    // when it's an NPC's turn, it acts by itself after a second. every device following the
    // fight does this; the turn transaction makes sure only one of them actually saves it.
    private func scheduleNPCTurnIfNeeded() {
        
        guard let fightID = currentFightID, !fight.complete, attackerIsNPC else { return }
        let turn = fight.turn
        let npcID = attackingCharacterID
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self = self, self.npcTurnStillPending(fightID: fightID, turn: turn, npcID: npcID) else { return }
            if !self.isWorking {
                self.takeNPCTurn()
            }
            // nobody can take an NPC's turn by hand, so if it didn't go through
            // (e.g. a network hiccup), try again rather than leave the fight stuck
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
                guard let self = self, self.npcTurnStillPending(fightID: fightID, turn: turn, npcID: npcID) else { return }
                self.scheduleNPCTurnIfNeeded()
            }
        }

    }

    // still the same NPC's same turn in the fight this device is following
    private func npcTurnStillPending(fightID: String, turn: Int, npcID: String) -> Bool {
        currentFightID == fightID
            && fight.turn == turn
            && attackingCharacterID == npcID
            && !fight.complete
            && attackerIsNPC
    }
    
    private func takeNPCTurn() {
        
        guard let npc = attacker, let team = attackerTeam else { return }
        
        func info(_ id: String) -> NPCFighterInfo {
            NPCFighterInfo(id: id, stats: stats(id))
        }
        
        // consumables in its bag that add hp
        let healingItems = (npc.bag ?? [:]).keys
            .filter { getItemType(itemID: $0) == "consumable" }
            .compactMap { itemModel.getItem(for: $0) }
            .filter { $0.impactsWhat == "hp" && $0.impact > 0 }
        
        let brain = NPCBrain(
            intelligence: npc.npcIntelligence,
            me: info(npc.characterID),
            allies: fight.standing(onTeam: team).map(info),
            enemies: fight.standing(onTeam: team == 1 ? 2 : 1).map(info),
            healingItems: healingItems
        )
        
        switch brain.decide() {
        case .attack(let targetID):
            performAttack(on: targetID, byNPC: true)
        case .useItem(let itemID, let targetID):
            performUseItem(itemID: itemID, on: targetID, byNPC: true)
        case .pass:
            performPass(byNPC: true)
        case .flee:
            performFlee(byNPC: true)
        }
        
    }

    // MARK: - helpers

    // consumables in the attacker's bag, for the item picker
    var attackerConsumables: [String] {
        guard let bag = attacker?.bag else { return [] }
        return bag.keys.sorted().filter { getItemType(itemID: $0) == "consumable" }
    }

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
