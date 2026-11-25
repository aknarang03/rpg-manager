//
//  Map.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 12/18/24.
//

import Foundation
import Firebase
import FirebaseDatabase

// position on the map image as a fraction of its size:
// (0, 0) is the top-left corner, (1, 1) the bottom-right, (0.5, 0.5) the center.
// this way an icon lands on the same spot of the map on every screen size.
// (older items were saved in screen points, so their values are > 1; see isLegacyPoints)
struct Coordinates{
    var x: CGFloat
    var y: CGFloat

    // true for positions saved before the switch to fractions
    var isLegacyPoints: Bool {
        return x > 1 || y > 1
    }
}

enum MapItemType: String, CaseIterable {
    case character = "character"
    case place = "place"
    case item = "item"
}

struct MapItem {
    
    var ref: DatabaseReference?
    var iconID: String
    var coordinates: Coordinates
    var type: String
    
    init (iconID: String, coordinates: Coordinates, type: String) {
        self.ref = nil
        self.iconID = iconID
        self.coordinates = coordinates
        self.type = type
    }
    
    init? (snapshot: DataSnapshot) {
     
        guard
            let value = snapshot.value as? [String: Any],
            let iconID = value["iconID"] as? String,
            let coordinatesDict = value["coordinates"] as? [String: CGFloat],
            let x = coordinatesDict["x"],
            let y = coordinatesDict["y"],
            let type = value["type"] as? String
        else {
            return nil
        }
                
        self.ref = snapshot.ref
        self.iconID = iconID
        self.coordinates = Coordinates(x: x, y: y)
        self.type = type
    }
    
    func toAnyObject () -> Dictionary<String, Any> {
        
        var dict: [String: Any] = [
            "iconID": self.iconID,
            "coordinates": [
                "x": self.coordinates.x,
                "y": self.coordinates.y
            ],
            "type": self.type
        ]
        
        return dict
        
    }
    
}
