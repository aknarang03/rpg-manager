//
//  CharacterDetailView.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/20/24.
//


import SwiftUI
import PhotosUI

struct CharacterDetailView: View {
        
    @StateObject var viewModel: CharacterDetailViewModel
    @EnvironmentObject var appState: AppState
    
    @Environment(\.dismiss) private var dismiss
    
    var character: Character
    
    // pass character to view model
    init(character: Character) {
        _viewModel = StateObject(wrappedValue: CharacterDetailViewModel(character: character))
        self.character = character
    }
    
    let userModel = UserModel.shared
    
    @State private var showPopup = false
    @State private var popupMessage = ""
    @State private var showDeleteConfirm = false
    
    var body: some View {
        
        // no NavigationView here: this screen is pushed inside the Characters tab's
        // NavigationView, and a nested one adds an empty nav bar (the gap at the top).
        // one List for the whole page so everything, including the bag, scrolls together.
        List {

                VStack {

                    Text(character.characterName)
                        .font(.largeTitle)
                        .padding(.bottom, 4)
                    Text("\(character.characterDescription)")
                    Text("\(character.alive ? "alive" : "dead") \(character.isPlayer ? "player" : "NPC (\(character.npcIntelligence.label.lowercased()))")")

                    if let iconURLString = character.iconURL, let url = URL(string: iconURLString) {
                        IconView(url: url)
                            .grayscale(!viewModel.character.alive ? 1 : 0) // dead: gray until revived (live copy, so a revive shows right away)
                            .padding(.top)
                    }

                }
                .frame(maxWidth: .infinity)
                .listRowSeparator(.hidden)

                VStack {
                    StatsView(viewModel: viewModel)
                }
                .listRowSeparator(.hidden)

                Text("created by: \(viewModel.uidToUsername(uid: character.creatorID))")
                    .frame(maxWidth: .infinity)

                VStack {
                    if character.heldItem == nil || character.heldItem == "" {
                        Text("holding nothing")
                    }
                    else if let holding = character.heldItem {
                        if let iconURLString = viewModel.getItem(itemID: holding).iconURL, let url = URL(string: iconURLString) {
                            IconView(url: url)
                        }
                        Text("holding: \(viewModel.itemIdToItemName(itemID: holding))")
                    } else {
                        Text("holding nothing")
                    }
                }
                .frame(maxWidth: .infinity)
                .listRowSeparator(.hidden)

                // heading + one row per item
                CharacterBagView(character: viewModel.character)

                    // a Spacer before each button and after the last one keeps them evenly spaced,
                    // whichever buttons are showing
                    HStack {

                        Spacer()

                        IconPicker { image in
                            viewModel.updateCharacterIcon(image: image)
                        }

                        Spacer()

                        DrawIconButton { image in
                            viewModel.updateCharacterIcon(image: image)
                        }

                        Spacer()

                        Button {
                            if viewModel.characterAlreadyInMap() {
                                viewModel.removeCharacterFromMap()
                            } else {
                                viewModel.addCharacterToMap()
                            }
                        } label: {
                            Image(systemName: viewModel.characterAlreadyInMap() ? "mappin.slash" : "mappin")
                                .font(.title2)
                        }
                        .accessibilityLabel(viewModel.characterAlreadyInMap() ? "Remove from map" : "Add to map")

                        if character.alive == false {
                            Spacer()
                            Button {
                                viewModel.reviveCharacter()
                            } label: {
                                Image(systemName: "bolt.heart.fill")
                                    .font(.title2)
                            }
                            .accessibilityLabel("Revive")
                        }

                        if (userModel.currentUser?.uid) != nil {
                            if youAreCurrentStoryCreator() || youAreCharacterCreator(character: character) {
                                Spacer()
                                Button {
                                    showDeleteConfirm = true
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.title2)
                                }
                                .accessibilityLabel("Delete")
                                .alert("Delete \(character.characterName)?", isPresented: $showDeleteConfirm) {
                                    Button("Delete", role: .destructive) {
                                        viewModel.deleteCharacter()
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
                    // borderless: otherwise tapping anywhere in this list row
                    // would trigger every button in it at once
                    .buttonStyle(.borderless)
                    .padding(.top)
                    .listRowSeparator(.hidden)

        } // List
        .listStyle(.plain)
        .navigationBarTitleDisplayMode(.inline)

    } // View
            
}


struct StatsView: View {
    
    // passed in from the parent, so @ObservedObject (redraws when stats change)
    @ObservedObject var viewModel: CharacterDetailViewModel
    
    var body: some View {
        
        StatRow(label: "health", value: viewModel.stats.health)
        StatRow(label: "attack", value: viewModel.stats.attack)
        StatRow(label: "defense", value: viewModel.stats.defense)
        StatRow(label: "speed", value: viewModel.stats.speed)
        StatRow(label: "agility", value: viewModel.stats.agility)
        HStack {
            Text("current hp: \(viewModel.stats.hp)/\(viewModel.stats.health)")
            ProgressView(value: Double(viewModel.stats.hp), total: Double(viewModel.stats.health))
                .progressViewStyle(LinearProgressViewStyle(tint: .blue))
                .frame(height: 8)
        }
        
    }
    
}

struct StatRow: View {
    
    var label: String
    var value: Int
    
    var body: some View {
        HStack {
            Text("\(label): \(value)")
            ProgressView(value: Double(value), total: 100)
                .progressViewStyle(LinearProgressViewStyle(tint: .blue))
                .frame(height: 8)
        }
    }
    
}
