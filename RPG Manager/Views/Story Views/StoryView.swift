//
//  StoryNavigationView.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/20/24.
//

import SwiftUI

struct StoryView: View {
    
    @StateObject var viewModel: StoryViewModel = StoryViewModel()
    @EnvironmentObject var appState: AppState
    
    var body: some View {
        
        // no NavigationView around the TabView: each tab has its own navigation,
        // and an outer one adds an extra empty nav bar (gap) on top of every tab
            TabView {
                CharacterListView()
                    .tabItem {
                        Label("Characters", systemImage: "figure.2")
                    }
                ItemListView()
                    .tabItem {
                        Label("Items", systemImage: "cross.vial.fill")
                    }
                FightView()
                    .tabItem {
                        Label("Fight", systemImage: "flame.fill")
                    }
                PlaceListView()
                    .tabItem {
                        Label("Places", systemImage: "mappin.and.ellipse")
                    }
                MapView()
                    .tabItem {
                        Label("Map", systemImage: "map.fill")
                    }
//                InfoView()
//                    .tabItem {
//                        Label("Info", systemImage: "info.circle.fill")
//                    }
                
            }
            .onAppear {
                viewModel.startObserving()
            }
            .onDisappear {
                viewModel.stopObserving()
            }
            .onChange(of: viewModel.isStoryDeleted) { oldval, newval in
                if newval {
                    appState.isInStory = false
                }
            }
//            .toolbar {
//                ToolbarItem(placement: .navigationBarLeading) {
//                    NavigationLink(destination: InfoView()) {
//                        Image(systemName: "gearshape")
//                    }
//                }
//            }
        
    }
    
    
}
