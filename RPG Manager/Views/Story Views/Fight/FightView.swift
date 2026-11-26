//
//  FightView.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/25/24.
//

import SwiftUI

struct FightView: View {
    
    @State private var showInfo: Bool = false
    
    @StateObject var viewModel: FightViewModel = FightViewModel()
    
    @EnvironmentObject var appState: AppState
    
    let characterModel = CharacterModel.shared
        
    var body: some View {
        
        NavigationStack {
            
            VStack {
                
                Spacer()
                
                if (!viewModel.fightOngoing) {
                    if let ended = viewModel.endedMessage {
                        Text(ended)
                            .multilineTextAlignment(.center)
                            .foregroundColor(.secondary)
                            .padding()
                    }
                    SetupFightView(viewModel: viewModel)
                }
                
                else { // FIGHT SCREEN CONTENT
                    
                    // who's turn is it
                    Text("\(characterModel.getCharacter(for: viewModel.attackingCharacterID)?.characterName ?? "Unknown")'s Turn")
                        .font(.largeTitle)
                        .padding()
                    
                    // only the character's creator or the story creator can take its turn
                    if !viewModel.canAct {
                        Text("Waiting for \(viewModel.attackerOwnerName())'s turn…")
                            .foregroundColor(.secondary)
                    }
                    
                    if let turnError = viewModel.turnError {
                        Text(turnError)
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                    
                    Spacer()
                    
                    HStack { // characters view
                        
                        Spacer()
                        CharacterView(isChar1: true, viewModel: viewModel)
                        Spacer()
                        CharacterView(isChar1: false, viewModel: viewModel)
                        Spacer()
                        
                    }
                    
                    Spacer()
                    
                    // each button takes an equal share of the row (maxWidth: .infinity),
                    // so they stay evenly spaced
                    HStack { // actions view

                        Button {
                            viewModel.attackAction()
                            viewModel.showCharacterBag = false
                        } label: {
                            FightActionLabel(title: "attack", systemImage: "figure.fencing")
                        }
                        .frame(maxWidth: .infinity)
                        .disabled(viewModel.showOutcome == true || viewModel.isWorking || !viewModel.canAct)

                        if let char = characterModel.getCharacter(for: viewModel.attackingCharacterID) {
                            if let bag = char.bag {
                                Button {
                                    viewModel.showCharacterBag = !viewModel.showCharacterBag
                                } label: {
                                    // same symbol as the Items tab
                                    FightActionLabel(title: "use item", systemImage: "cross.vial.fill")
                                }
                                .frame(maxWidth: .infinity)
                                .disabled(viewModel.showOutcome == true
                                          || viewModel.isWorking
                                          || bag.isEmpty
                                          || !viewModel.canAct
                                )
                            }
                        }

                        Button {
                            viewModel.passAction()
                            viewModel.showCharacterBag = false
                        } label: {
                            FightActionLabel(title: "pass", systemImage: "chevron.forward.2")
                        }
                        .frame(maxWidth: .infinity)
                        .disabled(viewModel.showOutcome == true || viewModel.isWorking || !viewModel.canAct)

                        Button {
                            viewModel.fleeAction()
                            viewModel.showCharacterBag = false
                        } label: {
                            FightActionLabel(title: "flee", systemImage: "figure.run")
                        }
                        .frame(maxWidth: .infinity)
                        .disabled(viewModel.showOutcome == true || viewModel.isWorking || !viewModel.canAct)

                    } // end actions view
                    .padding(.horizontal)
                    
                    // item picker on its own full-width row: squeezed into the actions row,
                    // the "use" button could get pushed out on narrower phones
                    if (viewModel.showCharacterBag == true) {
                        
                        HStack {
                            
                            Picker("Consumables", selection: $viewModel.itemToConsume) {
                                Text("Pick an item").tag("")
                                if (viewModel.character1Attacking()) {
                                    FightBagView(isChar1: true, viewModel: viewModel)
                                }
                                else {
                                    FightBagView(isChar1: false, viewModel: viewModel)
                                }
                            }
                            .pickerStyle(MenuPickerStyle())
                            
                            Button("use") {
                                viewModel.consumeItemAction()
                                viewModel.showCharacterBag = false
                            }
                            .fixedSize() // never shrink the button away
                            .disabled(
                                viewModel.itemToConsume == ""
                                || viewModel.isWorking
                                || !viewModel.canAct
                            )
                            
                        } // end use item hstack
                        .padding(.horizontal)
                        .padding(.top, 8)
                        
                    } // end show character bag
                    
                    Spacer()
                    
                    if (viewModel.showOutcome) { // outcome view
                        
                        VStack {
                            
                            Text(viewModel.showOutcomeStr)
                                .foregroundColor(.red)
                                .opacity(viewModel.showOutcome ? 1 : 0)
                            
                        }
                        
                    } // end outcome view
                    
                } // end fight screen content
                
                Spacer()
                
                if (viewModel.fightOngoing) {
                    HStack {
                        // stop ends the fight for everyone; leave only stops watching on this device
                        if viewModel.canControlEitherFighter {
                            Button {
                                viewModel.stopFight()
                            } label: {
                                FightActionLabel(title: "Stop", systemImage: "stop")
                            }
                            Spacer().frame(width: 40)
                        }
                        Button {
                            viewModel.leaveFight()
                        } label: {
                            FightActionLabel(title: "Leave", systemImage: "escape")
                        }
                    }
                } else {
                    Button("Start") {
                        viewModel.startFight()
                    }.disabled(!viewModel.shouldStart())

                    // say why Start is disabled
                    if let reason = viewModel.startBlockedReason() {
                        Text(reason)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                }
                
                Spacer()
                
            }
            .navigationBarTitle("Fight")
            .navigationBarItems(
                
                leading: Button(action: {
                    showInfo = true
                }
                               ) {
                    Image(systemName: "info.circle")
                },
                
                trailing: Button(action: {}, label: {
                    NavigationLink(destination: FightListView()) {
                         Image(systemName: "list.bullet").accessibilityLabel("Fights")
                    }
                }
                                )
            )
            .sheet(isPresented: $showInfo) {
                InfoView()
            }
            
        }
            
    }
    
}

struct FightBagView: View {
    
    let character: Character
    @ObservedObject var viewModel: FightViewModel
    
    init(isChar1: Bool, viewModel: FightViewModel) {
        
        self.viewModel = viewModel
        
        if isChar1 {
            character = viewModel.character1
        } else {
            character = viewModel.character2
        }
        
    }

    var body: some View {
        
        if let bag = character.bag {
            
            ForEach(bag.keys.sorted(), id: \.self) { itemID in
                
                if (viewModel.getItemType(itemID: itemID) == "consumable") {
                    Text(viewModel.itemIdToItemName(itemID: itemID))
                        .tag(itemID)
                }
                
            }
            
        }
        
    }
    
}

struct CharacterView: View {
    
    @ObservedObject var viewModel: FightViewModel
    
    let character: Character
    let stats: Stats
    let attacking: Bool
    
    init(isChar1: Bool, viewModel: FightViewModel) {
        
        self.viewModel = viewModel
        
        if isChar1 {
            character = viewModel.character1
            stats = viewModel.character1Stats
            attacking = viewModel.character1Attacking()
        } else {
            character = viewModel.character2
            stats = viewModel.character2Stats
            attacking = viewModel.character2Attacking()
        }
        
    }
    
    var body: some View {
        
        VStack {

            // character icon, with the held item's icon next to it
            HStack {

                if let iconURLString = character.iconURL, let url = URL(string: iconURLString) {
                    IconView(url: url)
                } else {
                    Rectangle() // to even out spacing
                        .frame(width: 30, height: 30)
                        .opacity(0)
                }

                if let holding = character.heldItem,
                   let iconURLString = viewModel.getItem(itemID: holding).iconURL,
                   let url = URL(string: iconURLString) {
                    IconView(url: url)
                }

            }

            if (attacking) {
                Text(character.characterName)
                    .font(.title)
            } else {
                Text(character.characterName)
            }
            
            Text("hp: \(stats.hp)/\(stats.health)")
            ProgressView(value: Double(stats.hp), total: Double(stats.health))
                .progressViewStyle(LinearProgressViewStyle(tint: .blue))
                .frame(height: 8)
            
            Text("holding \(viewModel.itemIdToItemName(itemID: character.heldItem ?? "nothing"))")

        }
        
    }
    
}


struct SetupFightView: View {
    
    @ObservedObject var viewModel: FightViewModel
    
    var body: some View {
        
        Text("Select Characters")
            .font(.largeTitle)
            .padding()
        
        Spacer()
        
        HStack {
            
            Spacer()
            
            Picker("Character", selection: $viewModel.character1ID) {
                if viewModel.characters.isEmpty {
                        Text("no characters available").tag(-1)
                } else {
                    ForEach(viewModel.characters, id: \.characterID) { character in
                        Text(character.characterName).tag(character.characterID)
                    }
                }
            }
            .pickerStyle(MenuPickerStyle())
            
            Spacer()
            
            Picker("Character", selection: $viewModel.character2ID) {
                if viewModel.characters.isEmpty {
                        Text("no characters available").tag(-1)
                } else {
                    ForEach(viewModel.characters, id: \.characterID) { character in
                        Text(character.characterName).tag(character.characterID)
                    }
                }
            }
            .pickerStyle(MenuPickerStyle())
            
            Spacer()
            
        }
        
        
    }
    
}

// a fight action button's label: icon above the text
struct FightActionLabel: View {

    let title: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.title2)
                .frame(height: 28) // same height for every icon, so the text lines up
            Text(title)
        }
    }

}
