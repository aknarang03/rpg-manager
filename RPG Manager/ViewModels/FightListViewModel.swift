//
//  FightListViewModel.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/26/24.
//


import Foundation
import Combine

class FightListViewModel: ObservableObject {
    
    let storyModel = StoryModel.shared
    let userModel = UserModel.shared
    let fightModel = FightModel.shared
    let characterModel = CharacterModel.shared
    
    private var cancellables: Set<AnyCancellable> = []
    
    @Published var fights: [Fight] = []

    init() {
        fightModel.$currentFights
            .sink { [weak self] newFights in self?.fights = newFights }
            .store(in: &cancellables)
    }
    
    func getCharacter(characterID: String) -> Character? {
        if let character = characterModel.getCharacter(for: characterID) {
            return character
        } else {
            return nil
        }
    }
    
    func getCharacterName (characterID: String) -> String {
        if let characterName = characterModel.getCharacter(for: characterID)?.characterName {
            return characterName
        } else {
            return "Unknown"
        }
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
    
    func removeFight(fightID: String) {
        fightModel.deleteFight(fightID: fightID)
    }

    // story creator only (checked in the view)
    func removeAllFights() {
        fightModel.deleteAllFights()
    }

}
