//
//  PlaceDetailViewModel.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 12/17/24.
//


import Foundation
import Combine
import PhotosUI

class PlaceDetailViewModel: ObservableObject {
    
    let userModel = UserModel.shared
    let storyModel = StoryModel.shared
    let characterModel = CharacterModel.shared
    let placeModel = PlaceModel.shared
    let mapItemModel = MapItemModel.shared

    @Published var place: Place

    // whether this place is on the map, so the +Map / -Map button updates
    @Published var isInMap: Bool = false

    private var cancellables: Set<AnyCancellable> = []
    
    init(place: Place) {
        self.place = place
        // keep this screen in sync with firebase: when the list in the model updates,
        // pick out our place by ID. (needed now that the view keeps one view model with @StateObject)
        placeModel.$currentPlaces
            .compactMap { $0.first(where: { $0.placeID == place.placeID }) }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] updated in self?.place = updated }
            .store(in: &cancellables)
        mapItemModel.$currentMapItems
            .map { $0.contains(where: { $0.iconID == place.placeID }) }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] inMap in self?.isInMap = inMap }
            .store(in: &cancellables)
    }

    func addPlaceToMap() {
        mapItemModel.addMapItemToStory(mapItem: MapItem(iconID: place.placeID, coordinates: Coordinates(x: 0.5, y: 0.5) /* center of the map */, type: MapItemType.place.rawValue))
    }

    func removePlaceFromMap() {
        mapItemModel.deleteMapItem(iconID: place.placeID)
    }
    
    func uidToUsername(uid: String) -> String {
        guard let username = userModel.getUsername(for: uid) else {
            print("Username not found for \(uid)")
            return "Unknown" // default username
        }
        return username
    }
    
    func deletePlace() {
        placeModel.deletePlace(placeID: place.placeID)
    }
    
    func updatePlaceIcon(image: UIImage) {
        placeModel.uploadPlaceIcon(image: image, imageID: idWithTimeInterval(), placeID: place.placeID) // this also calls function that updates database ref
    }

}
