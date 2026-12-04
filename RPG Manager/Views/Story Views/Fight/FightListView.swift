//
//  FightListView.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/26/24.
//


import SwiftUI

struct FightListView: View {
    
    @StateObject var viewModel: FightListViewModel = FightListViewModel()

    @State private var showClearAllConfirm = false
    // the fight waiting on "are you sure?" (nil when no popup)
    @State private var fightToDelete: String? = nil
    
    var body: some View {
        
        NavigationStack {
            
            List {
                
                ForEach(viewModel.fights, id: \.fightID) { fight in
                    
                    HStack {
                        
                        // first fighter of each team (the names say who else is in it)
                        TeamIconView(characterID: fight.team1.first, viewModel: viewModel)
                        
                        Image(systemName: "flame.fill")
                            .foregroundColor(.gray)
                        
                        TeamIconView(characterID: fight.team2.first, viewModel: viewModel)
                        
                        NavigationLink(destination: FightDetailView(fight: fight)) {
                            VStack(alignment: .leading) {
                                Text("\(viewModel.teamNames(fight.team1)) vs \(viewModel.teamNames(fight.team2))")
                            }
                        }
                        
                        Spacer()
                        
                        // fights that are still going can be joined from their detail page
                        if !fight.complete {
                            Text("LIVE")
                                .font(.caption2.bold())
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.red))
                        }
                        
                        Image(systemName: fight.complete ? "checkmark.circle" : "circle")               .foregroundColor(.gray)
                        
                    } //hstack
                    
                    .swipeActions {
                        
                        if youAreCurrentStoryCreator() {
                            
                            Button() {
                                fightToDelete = fight.fightID
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                    
                    
                    .padding()
                }
                
            }
            
        }
        
        .navigationBarTitle("Fights")
        .toolbar {
            // only the story creator can clear all fights
            if youAreCurrentStoryCreator() && !viewModel.fights.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear All", role: .destructive) {
                        showClearAllConfirm = true
                    }
                    .foregroundColor(.red)
                }
            }
        }
        .confirmationDialog("Delete all \(viewModel.fights.count) fights?", isPresented: $showClearAllConfirm, titleVisibility: .visible) {
            Button("Delete All Fights", role: .destructive) {
                viewModel.removeAllFights()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes every fight and its log for everyone in the story, including live ones. It can't be undone.")
        }
        // one popup for the whole list, not one per row
        .alert(
            "Delete this fight?",
            isPresented: Binding(
                get: { fightToDelete != nil },
                set: { if !$0 { fightToDelete = nil } }
            )
        ) {
            Button("Delete", role: .destructive) {
                if let fightID = fightToDelete {
                    viewModel.removeFight(fightID: fightID)
                }
                fightToDelete = nil
            }
            Button("Cancel", role: .cancel) { fightToDelete = nil }
        } message: {
            Text("This removes the fight and its log for everyone. It can't be undone.")
        }

        
    }
    
    
}

// a fighter's icon in the fights list (a question mark if there's no icon)
struct TeamIconView: View {

    let characterID: String?
    @ObservedObject var viewModel: FightListViewModel

    var body: some View {
        if let id = characterID,
           let iconURLString = viewModel.getCharacter(characterID: id)?.iconURL,
           let url = URL(string: iconURLString) {
            IconView(url: url)
                .grayscale(viewModel.getCharacter(characterID: id)?.alive == false ? 1 : 0) // dead: gray until revived
        } else {
            Image(systemName: "questionmark.app.fill")
                .foregroundColor(.gray)
        }
    }

}
