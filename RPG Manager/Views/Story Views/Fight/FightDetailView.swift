//
//  FightDetailView.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/26/24.
//


import SwiftUI

struct FightDetailView: View {
    
    @StateObject var viewModel: FightDetailViewModel
    
    var fight: Fight
    
    // pass fight to view model
    init(fight: Fight) {
        _viewModel = StateObject(wrappedValue: FightDetailViewModel(fight: fight))
        self.fight = fight
    }

    var body: some View {
                    
        VStack {
            
            if (viewModel.fight.complete) {
                
                if !viewModel.winners().isEmpty {
                    
                    VStack {
                        
                        Text(viewModel.winners().count == 1 ? "Winner" : "Winners")
                            .font(.largeTitle)
                            .padding()
                        
                        Image(systemName: "crown.fill")
                            .foregroundColor(.gray)
                        
                        HStack(spacing: 16) {
                            ForEach(viewModel.winners(), id: \.characterID) { winner in
                                VStack {
                                    if let iconURLString = winner.iconURL, let url = URL(string: iconURLString) {
                                        IconView(url: url)
                                    }
                                    Text(winner.characterName)
                                        .font(.title3)
                                }
                            }
                        }
                        
                    } // winner stack
                    
                } // show winner condition
                
                else { // complete but no winner
                    
                    Text("ended with no winner")
                        .font(.title3)
                    
                }
                
                Divider()
                Spacer()
                
            } // complete view condition
            
            else {
                
                Button("Join Fight") {
                    NavigationUtil.popToRootView()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        NotificationCenter.default.post(name: Notification.Name("resumeFight"), object: fight)
                    }
                }
                
            } // incomplete view condition
            
            Spacer()
            
            ScrollView {
                
                if let outcomes = viewModel.fight.outcomes {
                    
                    VStack() {
                        
                        ForEach(Array(outcomes.enumerated()), id: \.offset) { index, outcome in
                            Text(outcome)
                        }
                        
                    }
                    
                    
                }
                
            } // scroll view
            
        } // vstack
        
            
        .navigationBarTitle("\(viewModel.teamNames(fight.team1)) vs \(viewModel.teamNames(fight.team2))")
        
    }
    
    
}
