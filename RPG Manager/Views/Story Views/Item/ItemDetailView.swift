//
//  ItemDetailView.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/20/24.
//


import SwiftUI
import PhotosUI


struct ItemDetailView: View {
    
    @StateObject var viewModel: ItemDetailViewModel
    @EnvironmentObject var appState: AppState
    
    @Environment(\.dismiss) private var dismiss

    @State private var showDeleteConfirm = false
    
    var item: Item
    
    // pass item to view model
    init(item: Item) {
        _viewModel = StateObject(wrappedValue: ItemDetailViewModel(item: item))
        self.item = item
    }
    
    let userModel = UserModel.shared

    var body: some View {
        
        // no NavigationView here: this page is pushed onto the Items tab's navigation stack,
        // and a second one inside it adds an empty bar (the gap at the top)
            
            VStack {
                
                Text(item.itemName)
                    .font(.largeTitle)
                    .padding()
                Text(item.itemDescription)
                
                Spacer()
                
                if let iconURLString = item.iconURL, let url = URL(string: iconURLString) {
                    IconView(url: url)
                }
                
                Spacer()
                
                if item.impact > 0 {
                    Text("impact: +\(item.impact) \(item.impactsWhat)")
                } else {
                    Text("impact: \(item.impact) \(item.impactsWhat)")
                }
                Text("type: \(item.type)")

                Spacer()
                
                Text("created by: \(viewModel.uidToUsername(uid: item.creatorID))")
                
                Spacer()
                Divider()
                Spacer()
                                
                // Dropdown to select character
                Picker("Character", selection: $viewModel.characterID) {
                    ForEach(viewModel.characters, id: \.characterID) { character in
                        Text(character.characterName).tag(character.characterID)
                    }
                }
                .pickerStyle(MenuPickerStyle())
                .padding()

                Button("Give Item to Character") {
                    viewModel.addItemToBag()
                    if (viewModel.item.type == "passive") {
                        viewModel.applyPassiveStatChanges()
                    }
                }
                .padding()
                .disabled(viewModel.characterID.isEmpty || !viewModel.selectedCharIsAlive())

                Spacer()
                
                HStack {
                    
                    Spacer()
                    
                    IconPicker { image in
                        viewModel.updateItemIcon(image: image)
                    }

                    Spacer()

                    DrawIconButton { image in
                        viewModel.updateItemIcon(image: image)
                    }
                    
                    if (userModel.currentUser?.uid) != nil {
                        if youAreCurrentStoryCreator() || youAreItemCreator(item: item) {
                            Spacer()
                            Button {
                                showDeleteConfirm = true
                            } label: {
                                Image(systemName: "trash")
                                    .font(.title2)
                            }
                            .accessibilityLabel("Delete")
                            .alert("Delete \(item.itemName)?", isPresented: $showDeleteConfirm) {
                                Button("Delete", role: .destructive) {
                                    viewModel.deleteItem()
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
