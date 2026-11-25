//
//  CharacterDetailViewModel.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/20/24.
//

import Foundation
import Combine
import PhotosUI

class CharacterDetailViewModel: ObservableObject {
    
    let userModel = UserModel.shared
    let itemModel = ItemModel.shared
    let characterModel = CharacterModel.shared
    let mapItemModel = MapItemModel.shared
    
    @Published var itemID: String = ""
    @Published var itemType: String = ""
    @Published var itemAction: () -> Void = {}
    
    @Published var character: Character
    @Published var stats: Stats
    
    private var cancellables: Set<AnyCancellable> = []
    
    init(character: Character) {
        self.character = character
        self.stats = characterModel.getTruncatedStats(characterID: character.characterID)
        // keep this screen in sync with firebase: when the list in the model updates,
        // pick out our character by ID. (needed now that the view keeps one view model with @StateObject)
        characterModel.$currentCharacters
            .compactMap { $0.first(where: { $0.characterID == character.characterID }) }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] updated in
                guard let self = self else { return }
                self.character = updated
                self.stats = self.characterModel.getTruncatedStats(characterID: updated.characterID)
            }
            .store(in: &cancellables)
        // track whether this character is on the map so the +Map / -Map button updates
        mapItemModel.$currentMapItems
            .map { $0.contains(where: { $0.iconID == character.characterID }) }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] inMap in self?.isInMap = inMap }
            .store(in: &cancellables)
    }
    
    func uidToUsername(uid: String) -> String {
        guard let username = userModel.getUsername(for: uid) else {
            print("Username not found for \(uid)")
            return "Unknown" // default username
        }
        return username
    }
    
    func addCharacterToMap() {
        mapItemModel.addMapItemToStory(mapItem: MapItem(iconID: character.characterID, coordinates: Coordinates(x: 0.5, y: 0.5) /* center of the map */, type: MapItemType.character.rawValue))
    }
    
    func removeCharacterFromMap() {
        mapItemModel.deleteMapItem(iconID: character.characterID)
    }
    
    @Published var isInMap: Bool = false
    
    func characterAlreadyInMap() -> Bool {
        return isInMap
    }
    
    func itemIdToItemName(itemID: String) -> String {
        
        guard let itemName = itemModel.getItemName(for: itemID) else {
            print("Item name not found for \(itemID)")
            return "Unknown" // default item name
        }
        return itemName
        
    }
    
    func getItem(itemID: String) -> Item {
        guard let item = itemModel.getItem(for: itemID) else {
            print("Item not found for \(itemID)")
            return Item(itemID: "", creatorID: "", itemName: "", itemDescription: "", impactsWhat: "", impact: 0, type: "", iconURL: "")
        }
        return item
    }
    
    func deleteCharacter() {
        characterModel.deleteCharacter(characterID: character.characterID)
    }
    
    func updateCharacterIcon(image: UIImage) {
        characterModel.uploadCharacterIcon(image: image, imageID: idWithTimeInterval(), characterID: character.characterID) // this also calls function that updates database ref
    }
    
    func reviveCharacter() {
        var updateCharacter = character
        if updateCharacter.stats.health > 100 {
            updateCharacter.stats.hp = 100
        } else {
            updateCharacter.stats.hp = updateCharacter.stats.health
        }
        updateCharacter.alive = true
        characterModel.updateCharacter(character: updateCharacter)
    }

}
