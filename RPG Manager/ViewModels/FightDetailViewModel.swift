//
//  OtherFightViewModel.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/26/24.
//


import Foundation
import Combine

class FightDetailViewModel: ObservableObject {
    
    let fightModel = FightModel.shared
    let characterModel = CharacterModel.shared
    
    @Published var fight: Fight
    
    private var cancellables: Set<AnyCancellable> = []
    
    init(fight: Fight) {
        self.fight = fight
        // keep this screen in sync with firebase: when the list in the model updates,
        // pick out our fight by ID. (needed now that the view keeps one view model with @StateObject)
        fightModel.$currentFights
            .compactMap { $0.first(where: { $0.fightID == fight.fightID }) }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] updated in self?.fight = updated }
            .store(in: &cancellables)
    }
    
    // the winning team's characters (empty if there's no winner)
    func winners() -> [Character] {
        guard let team = fight.winningTeam else { return [] }
        return fight.members(ofTeam: team).compactMap { characterModel.getCharacter(for: $0) }
    }

    // "A", "A & B", or "A, B & C"
    func teamNames(_ ids: [String]) -> String {
        let names = ids.map { getCharacterName(characterID: $0) }
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return "\(names[0]) & \(names[1])"
        default: return names.dropLast().joined(separator: ", ") + " & " + names.last!
        }
    }
    
    func getCharacterName (characterID: String) -> String {
        if let characterName = characterModel.getCharacter(for: characterID)?.characterName {
            return characterName
        } else {
            return "Unknown"
        }
    }

}
