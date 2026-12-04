//
//  PlaceDetailView.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 12/17/24.
//


import SwiftUI
import PhotosUI


struct PlaceDetailView: View {
    
    @StateObject var viewModel: PlaceDetailViewModel
    @EnvironmentObject var appState: AppState
    
    @Environment(\.dismiss) private var dismiss

    @State private var showDeleteConfirm = false
    
    var place: Place
    
    // pass place to view model
    init(place: Place) {
        _viewModel = StateObject(wrappedValue: PlaceDetailViewModel(place: place))
        self.place = place
    }
    
    let userModel = UserModel.shared

    var body: some View {

        // no NavigationView here: this page is pushed onto the Places tab's navigation
        // stack, and a second one inside it adds an empty bar (the gap at the top)
        VStack {
                
                Text(place.placeName)
                    .font(.largeTitle)
                    .padding()
                Text(place.placeDescription)
                
                Spacer()
                
                if let iconURLString = place.iconURL, let url = URL(string: iconURLString) {
                    IconView(url: url)
                }
                
                Spacer()
                
                Text("created by: \(viewModel.uidToUsername(uid: place.creator))")
                
                Spacer()
                Divider()
                Spacer()
                          
                HStack {
                    
                    Spacer()
                    
                    IconPicker { image in
                        viewModel.updatePlaceIcon(image: image)
                    }

                    Spacer()

                    DrawIconButton { image in
                        viewModel.updatePlaceIcon(image: image)
                    }

                    Spacer()

                    Button {
                        if viewModel.isInMap {
                            viewModel.removePlaceFromMap()
                        } else {
                            viewModel.addPlaceToMap()
                        }
                    } label: {
                        Image(systemName: viewModel.isInMap ? "mappin.slash" : "mappin")
                            .font(.title2)
                    }
                    .accessibilityLabel(viewModel.isInMap ? "Remove from map" : "Add to map")

                    if (userModel.currentUser?.uid) != nil {
                        if youAreCurrentStoryCreator() || youArePlaceCreator(place: place) {
                            Spacer()
                            Button {
                                showDeleteConfirm = true
                            } label: {
                                Image(systemName: "trash")
                                    .font(.title2)
                            }
                            .accessibilityLabel("Delete")
                            .alert("Delete \(place.placeName)?", isPresented: $showDeleteConfirm) {
                                Button("Delete", role: .destructive) {
                                    viewModel.deletePlace()
                                    dismiss()
                                }
                                Button("Cancel", role: .cancel) {}
                            } message: {
                                Text("This can't be undone.")
                            }
                        }
                    }
                    
                    Spacer()
                    
                }
                
                Spacer()

            }

    }
    
}
