//
//  InfoView.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 12/17/24.
//

import SwiftUI

struct InfoView: View {
    
    @StateObject var viewModel: InfoViewModel = InfoViewModel()
    @EnvironmentObject var appState: AppState

    @State private var showDeleteStoryConfirm = false
    // the collaborator waiting on "are you sure?" (nil when no popup)
    @State private var collaboratorToRemove: String? = nil

    let userModel = UserModel.shared
    
    var body: some View {
        
        NavigationView {
            
            VStack {
                
                Text(viewModel.currentStory.storyName)
                    .font(.largeTitle)
                    .padding()
                Text(viewModel.currentStory.storyDescription)
                
                Spacer()
                Spacer()
                                
                List {
                    
                    VStack(alignment: .leading) {
                        HStack {
                            Text("\(viewModel.uidToUsername(uid: viewModel.getCreator()))")
                            Spacer()
                            Image(systemName: "crown.fill")
                                .foregroundColor(.gray)
                        }
                    }.padding()
                    
                    ForEach(viewModel.collaborators, id: \.self) { collaborator in
                        
                        VStack(alignment: .leading) {
                            Text(viewModel.uidToUsername(uid: collaborator))
                        }
                        
                        .swipeActions {
                            
                            if youAreCurrentStoryCreator() {
                                
                                Button() {
                                    collaboratorToRemove = collaborator
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                        
                        
                        .padding()
                    }
                    
                } // list
                // on the list, not each row, so there's only one popup
                .alert(
                    "Remove \(viewModel.uidToUsername(uid: collaboratorToRemove ?? "")) from this story?",
                    isPresented: Binding(
                        get: { collaboratorToRemove != nil },
                        set: { if !$0 { collaboratorToRemove = nil } }
                    )
                ) {
                    Button("Remove", role: .destructive) {
                        if let uid = collaboratorToRemove {
                            viewModel.removeCollaborator(uid: uid)
                        }
                        collaboratorToRemove = nil
                    }
                    Button("Cancel", role: .cancel) { collaboratorToRemove = nil }
                }

                NavigationLink(destination: AddCollaboratorView()) {
                     Text("Add Collaborator")
                }
                
                Spacer()
                Spacer()
                
                if (userModel.currentUser?.uid) != nil {
                    if youAreCurrentStoryCreator() {
                        Spacer()
                        Button("Delete Story") {
                            showDeleteStoryConfirm = true
                        }
                        .alert("Delete \(viewModel.currentStory.storyName)?", isPresented: $showDeleteStoryConfirm) {
                            Button("Delete", role: .destructive) {
                                viewModel.deleteStory()
                                appState.isInStory = false
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("This deletes the story and everything in it for everyone. It can't be undone.")
                        }
                    }
                }
                
            }
            
            .navigationBarItems(
                leading: Button("Stories") { appState.isInStory = false }
            )
            
        }
            
    }
    
}
