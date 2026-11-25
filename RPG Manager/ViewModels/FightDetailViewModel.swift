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
    
    func getWinner() -> Character {
        // it is checked in the view that a winner exists
        let winner = characterModel.getCharacter(for: fight.winner!)!
        return winner
    }
    
    func getCharacterName (characterID: String) -> String {
        if let characterName = characterModel.getCharacter(for: characterID)?.characterName {
            return characterName
        } else {
            return "Unknown"
        }
    }

}
