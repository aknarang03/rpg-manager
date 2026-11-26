//
//  CharacterBagView.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/26/24.
//

import SwiftUI

struct CharacterBagView: View {
    
    @StateObject var viewModel: CharacterBagViewModel
    
    var character: Character
    
    // pass character to view model
    init(character: Character) {
        _viewModel = StateObject(wrappedValue: CharacterBagViewModel(character: character))
        self.character = character
    }
        
    @State private var showPopup = false
    @State private var popupMessage = ""
    // the bag item waiting on "are you sure?" (nil when no popup)
    @State private var itemToRemove: String? = nil

    var body: some View {
        
        // no List or VStack here: these rows go straight into CharacterDetailView's List,
        // so the whole character page scrolls together (and swipe to delete still works)
        Group {
            
            // the alert is attached to the heading only; modifiers on a Group get
            // copied onto every row, which would attach one alert per bag item
            Text("Bag")
                .font(.title2)
                .padding(.top)
                .listRowSeparator(.hidden)
                .alert(popupMessage, isPresented: $showPopup) {
                    
                    if (viewModel.itemType == "consumable" || viewModel.itemType == "equippable") {
                        Button("Yes", role: .none) {
                            viewModel.itemAction()
                        }
                        Button("No", role: .cancel) {
                            showPopup=false
                        }
                    } else {
                        Button("OK", role: .cancel) {
                            showPopup=false
                        }
                    }
                    
                } // alert
                // also on the heading, so there's one popup instead of one per row
                .alert(
                    "Remove one \(viewModel.itemIdToItemName(itemID: itemToRemove ?? "")) from the bag?",
                    isPresented: Binding(
                        get: { itemToRemove != nil },
                        set: { if !$0 { itemToRemove = nil } }
                    )
                ) {
                    Button("Remove", role: .destructive) {
                        if let itemID = itemToRemove {
                            viewModel.itemID = itemID
                            viewModel.deleteItem(characterID: character.characterID)
                        }
                        itemToRemove = nil
                    }
                    Button("Cancel", role: .cancel) { itemToRemove = nil }
                }

            if let bag = character.bag {
                
                if bag.isEmpty {
                    Text("Bag is empty")
                        .foregroundColor(.gray)
                        .italic()
                }
                
                else {
                    
                        ForEach(bag.keys.sorted(), id: \.self) { itemID in
                            
                            HStack {
                                
                                if let iconURLString = viewModel.getItem(itemID: itemID).iconURL, let url = URL(string: iconURLString) {
                                    IconView(url: url)
                                }
                                
                                Text(viewModel.itemIdToItemName(itemID: itemID))
                                
                                Button("") {
                                    viewModel.itemID = itemID
                                    switch viewModel.getItemType(itemID: itemID) {
                                    case "consumable":
                                        popupMessage = "Consume \(viewModel.itemIdToItemName(itemID: itemID))?"
                                        viewModel.itemType = "consumable"
                                        viewModel.itemAction = { viewModel.consumeItem(characterID: character.characterID) }
                                    case "equippable":
                                        viewModel.itemType = "equippable"
                                        if (character.heldItem == viewModel.itemID) {
                                            viewModel.itemAction = { viewModel.unequipItem(characterID: character.characterID) }
                                            popupMessage = "Unequip \(viewModel.itemIdToItemName(itemID: itemID))?"
                                        } else {
                                            viewModel.itemAction = { viewModel.equipItem(characterID: character.characterID) }
                                            popupMessage = "Equip \(viewModel.itemIdToItemName(itemID: itemID))?"
                                        }
                                    case "passive":
                                        popupMessage = "\(viewModel.itemIdToItemName(itemID: itemID)) is passive."
                                        viewModel.itemType = "passive"
                                        viewModel.itemAction = { print("item is passive") }
                                    default:
                                        popupMessage = "Invalid item"
                                        viewModel.itemType = "unknown"
                                        viewModel.itemAction = { print("item is unknown") }
                                    }
                                    showPopup=true
                                }.frame(width: 0, height: 0)
                                    .disabled(character.alive == false)
                                
                                Spacer()
                                
                                if itemID == character.heldItem {
                                    Image(systemName: "hand.palm.facing.fill")
                                }
                                
                                if (viewModel.getItemType(itemID: itemID) != "equippable") {
                                    Text("x\(bag[itemID] ?? 0)")
                                        .foregroundColor(.gray)
                                }
                                
                            } // HStack
                            
                            .swipeActions {
                                
                                if (youAreCharacterCreator(character: character) || youAreCurrentStoryCreator()) && character.alive {
                                    
                                    Button() {
                                        itemToRemove = itemID
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                    
                                }
                                
                            } // swipeActions
                            
                            
                        } // ForEach
                    
                }
                
            } else {
                Text("Bag is empty")
                    .foregroundColor(.gray)
                    .italic()
            }
            
        } // Group
        
    } // View

}
