//
//  ItemsModel.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/30/24.
//

import Foundation
import FirebaseAuth
import FirebaseDatabase
import FirebaseStorage
import PhotosUI

class ItemModel {
    
    static let shared = ItemModel()
    
    var itemObserverHandle: UInt?
    @Published var currentItems: [Item] = []

    let storyModel = StoryModel.shared
    let storyDBRef = Database.database().reference(withPath: "Stories")
    
    func getItemName(for itemID: String) -> String? {
        return currentItems.first(where: { $0.itemID == itemID })?.itemName
    }
    
    func getIconUrl(for itemID: String) -> String? {
        return currentItems.first(where: { $0.itemID == itemID })?.iconURL
    }
    
    func getItem(for itemID: String) -> Item? {
        return currentItems.first(where: { $0.itemID == itemID })
    }
    
    func addItemToStory(item: Item) {
        let storyRef = Database.database().reference().child("Stories").child(storyModel.currentStoryID)
        let itemRef = storyRef.child("Items").child(item.itemID)
        itemRef.setValue(item.toAnyObject())
    }
    
    func deleteItem(itemID: String) {
        // first, while we still know what the item does: take it out of every bag
        if let item = getItem(for: itemID) {
            removeFromAllBags(item: item)
        }
        let storyRef = Database.database().reference().child("Stories").child(storyModel.currentStoryID)
        let itemRef = storyRef.child("Items").child(itemID)
        itemRef.removeValue()
    }

    // removes a deleted item from every character's bag and undoes what it was doing to them,
    // the same way deleting it from a bag does: unequip it if it's held, and take passive
    // stat changes back off (once per copy, since each copy given applied them once)
    private func removeFromAllBags(item: Item) {
        for character in CharacterModel.shared.currentCharacters {
            guard let quantity = character.bag?[item.itemID] else { continue }

            var updated = character
            var timesToUndo = 0
            if updated.heldItem == item.itemID {
                updated.heldItem = nil
                timesToUndo += 1
            }
            if item.type == "passive" {
                timesToUndo += quantity
            }
            for _ in 0..<timesToUndo {
                updated = unapplyStatChanges(to: updated, item: item)
            }

            updated.bag?.removeValue(forKey: item.itemID)
            if updated.stats.hp <= 0 {
                updated.alive = false
            }
            // one write per character, so the changes don't overwrite each other
            CharacterModel.shared.updateCharacter(character: updated)
        }
    }
    
    func observeCurrentItems() {
        
        if let story: Story = storyModel.currentStory {
            
            print("observing items for story: \(story.storyID)")
            
            let itemsRef = storyDBRef.child(story.storyID).child("Items")
            
            itemObserverHandle = itemsRef.observe(.value, with: { snapshot in
                
                print("items snapshot: \(snapshot.value ?? "No data")")
                
                var tempItems: [Item] = []
                for child in snapshot.children {
                    if let data = child as? DataSnapshot,
                       let item = Item(snapshot: data) {
                        tempItems.append(item)
                    } else {
                        print("could not append")
                    }
                }
                self.currentItems.removeAll()
                self.currentItems = tempItems
                print("items in observeCurrentItems: \(self.currentItems.count)")
            })
        }
        
    }
    
    func cancelCurrentItemsObserver() {
        print("cancel current story item observer")
        if let story: Story = storyModel.currentStory {
            if let observerHandle = itemObserverHandle {
                let itemsRef = storyDBRef.child(story.storyID).child("Items")
                itemsRef.removeObserver(withHandle: observerHandle)
            }
        }
    }
    
    func uploadItemIcon(image: UIImage, imageID: String, itemID: String) {
        
        let storageRef = Storage.storage().reference()
        let imageRef = storageRef.child("images/\(imageID).png")
        
        guard let imageData = image.pngData() else {
            print("failed to get image data")
            return
        }
        
        let metadata = StorageMetadata()
        metadata.contentType = "image/png"
        
        imageRef.putData(imageData, metadata: metadata) { metadata, error in
            
            if let error = error {
                print("cannot upload; \(error.localizedDescription)")
                return
            }

            // url for character
            imageRef.downloadURL { url, error in
                if let error = error {
                    print("cannot get download URL; \(error.localizedDescription)")
                } else if let url = url {
                    print("got download URL; \(url.absoluteString)")
                    self.updateItemIcon(itemID: itemID, imageURL: url.absoluteString)
                }
            }
        }
        
    }
    
    func updateItemIcon(itemID: String, imageURL: String) {
        let storyRef = Database.database().reference().child("Stories").child(storyModel.currentStoryID)
        if var item = self.getItem(for: itemID) {
            item.iconURL = imageURL
            let itemRef = storyRef.child("Items").child(item.itemID)
            itemRef.setValue(item.toAnyObject())
        }
    }
    
}
