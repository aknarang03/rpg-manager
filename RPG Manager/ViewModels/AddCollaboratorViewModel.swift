//
//  AddCollaboratorViewModel.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/20/24.
//

import Foundation

class AddCollaboratorViewModel: ObservableObject {
    
    let storyModel = StoryModel.shared
    let userModel = UserModel.shared
    
    @Published var username: String = ""
    
    // why the last add didn't work (shown on screen)
    @Published var errorMessage: String? = nil

    // returns true if the collaborator was added
    func addCollaborator() -> Bool {
        
        if (username == userModel.currentUser?.username) {
            print("Cannot add yourself")
            errorMessage = "You can't add yourself."
            return false
        }
        if (username == userModel.getUsername(for: storyModel.currentStory!.creator)) {
            print("Cannot add creator")
            errorMessage = "That's the story's creator."
            return false
        }
        
        guard let newCollaborator = userModel.getId(for: username)
        else {
            print("Cannot find user by this username")
            errorMessage = "No user with that username."
            return false
        }
                
        storyModel.addCollaboratorToStory(collaboratorID: newCollaborator)
        errorMessage = nil
        return true
        
    }

}
