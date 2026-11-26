//
//  ProfileVieq.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/25/24.
//

import SwiftUI

struct ProfileView: View {
    
    @StateObject var viewModel: ProfileViewModel = ProfileViewModel()
    @EnvironmentObject var appState: AppState

    @State private var showDeleteConfirm = false

    let userModel = UserModel.shared
    
    var body: some View {
        
        NavigationView {
            
            VStack {
                
                Spacer()
                
                if let user = userModel.currentUser {
                    
                    Text(user.username)
                        .font(.largeTitle)
                        .padding()
                    Text("email: \(user.email)")
                    
                }
                
                Spacer()
                Spacer()
                
                Button("Delete Account") {
                    showDeleteConfirm = true
                }
                .alert("Delete your account?", isPresented: $showDeleteConfirm) {
                    Button("Delete", role: .destructive) {
                        Task {
                            await viewModel.deleteAccount()
                            appState.isLoggedIn = false
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("This can't be undone.")
                }
                
                Spacer()
                    
            }
            
        }
            
    }
    
}
