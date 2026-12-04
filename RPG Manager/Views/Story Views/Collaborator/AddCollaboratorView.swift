//
//  AddCollaboratorView.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/20/24.
//

import SwiftUI

struct AddCollaboratorView: View {
    
    @StateObject var viewModel: AddCollaboratorViewModel = AddCollaboratorViewModel()
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss // back to the list after adding

    var body: some View {
                    
        VStack {
            TextField(
                "username",
                text: $viewModel.username
            )
            .autocapitalization(.none)
            .disableAutocorrection(true)
            .padding(.top)
            
            Button ("Add") {
                // only go back if it worked; otherwise the reason shows below
                if viewModel.addCollaborator() {
                    dismiss()
                }
            }.disabled(viewModel.username == "")
            
            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
            }

            Spacer()
            
        }
            
        .navigationBarTitle("Add Collaborator")
        
    }
    
}
    
