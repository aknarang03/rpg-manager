//
//  MapViewModel.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 12/17/24.
//


import Foundation
import Combine
import PhotosUI

class MapViewModel: ObservableObject {
    
    @Published var currentStory: Story?
            
    private let storyModel = StoryModel.shared
    private let mapItemModel = MapItemModel.shared
    private let characterModel = CharacterModel.shared
    private let placeModel = PlaceModel.shared
    
    private var cancellables: Set<AnyCancellable> = []
    @Published var mapItems: [MapItem] = []
    
    @Published var mapImage: UIImage? = nil

    @Published var isUploading: Bool = false
    @Published var uploadError: String? = nil

    // dead characters' icons are shown in gray; kept up to date so a revive turns them back
    @Published var deadCharacterIDs: Set<String> = []


    init() {
        storyModel.$currentStory
            .receive(on: DispatchQueue.main)
            .assign(to: &$currentStory)
        mapItemModel.$currentMapItems
            .receive(on: DispatchQueue.main)
            // places first, so they're drawn underneath characters
            .map { items in items.sorted { MapViewModel.layer(of: $0) < MapViewModel.layer(of: $1) } }
            .sink { [weak self] newItems in self?.mapItems = newItems
            print("map items update")}
            .store(in: &cancellables)
        characterModel.$currentCharacters
            .map { Set($0.filter { !$0.alive }.map { $0.characterID }) }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .assign(to: &$deadCharacterIDs)
    }

    func isDead(item: MapItem) -> Bool {
        item.type == MapItemType.character.rawValue && deadCharacterIDs.contains(item.iconID)
    }

    func updateStoryMapImg(image: UIImage) {
        isUploading = true
        uploadError = nil
        // this also calls function that updates database ref
        storyModel.uploadMapImg(image: image, imageID: idWithTimeInterval()) { [weak self] error in
            self?.isUploading = false
            self?.uploadError = error
        }
    }
    
    // drawing order on the map: lower layers are drawn first (underneath)
    private static func layer(of item: MapItem) -> Int {
        switch item.type {
        case MapItemType.place.rawValue: return 0
        case MapItemType.character.rawValue: return 2
        default: return 1
        }
    }

    func getIcon(type: String, id: String) -> String {
        var url = ""
        if type == MapItemType.character.rawValue {
            url = characterModel.getIconUrl(for: id) ?? ""
        } else if type == MapItemType.place.rawValue {
            url = placeModel.getIconUrl(for: id) ?? ""
        }
        return url
    }
    
    func updatePosition(item: MapItem) {
        // update our local copy right away so the icon stays where it was dropped.
        // otherwise it briefly shows the old position until firebase's observer
        // sends the new one back (the flicker).
        if let index = mapItems.firstIndex(where: { $0.iconID == item.iconID }) {
            mapItems[index] = item
        }
        mapItemModel.updateMapItem(mapItem: item)
    }
    
    func observe() {
        mapItemModel.observeCurrentMapItems()
    }
    
    func stopObserve() {
        mapItemModel.cancelCurrentMapItemsObserver()
    }
    
    func refreshMapItems() {
        mapItems = mapItemModel.currentMapItems
    }
    
    //PLAN
    
    // map view shows the uploaded image.
    
    // in places and characters detail views, there should be a button "add to map". this would add their icon to the map (or some default icon if there was none uploaded...) the icon should actually reference the character or place, so that later i can add tapping on it to open the detail view.
    // i have to think of how to structure this in database. maybe each story has a "Map", which has a list of IDs of what has been added to it, which I can then use to a) ensure no duplicates and b) reference stuff and c) get the icon.
    // each ID would also have coordinates so that the map can load again as it was when someone reopens it. and so that it updates for every user.
    
    // eventually I should add that if a character is touching a place on the map, it marks them as being there, and character would have a current location attribute.
    // also character icons should be a layer above the places so that they go on top.

    
    
    
    
//    let storyModel = StoryModel.shared
//    let userModel = UserModel.shared
//    
//    private var cancellables: Set<AnyCancellable> = []
//

}
