//
//  MapView.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 12/15/24.
//

import SwiftUI

struct MapView: View {
    
    // @StateObject (not @ObservedObject) so SwiftUI keeps the same view model alive
    // instead of making a new one every time a parent view redraws
    @StateObject var viewModel: MapViewModel = MapViewModel()

    @State private var showInfo: Bool = false

    // where an icon is while it's being dragged (iconID -> position).
    // kept locally so we only write to firebase once, when the drag ends.
    @State private var dragPositions: [String: CGPoint] = [:]

    // where the map image is drawn on screen (reported by MapImageView)
    @State private var imageFrame: CGRect = .zero

    // half of IconView's 30x30 size, so the whole icon stays on the map, not just its center
    private let iconHalfSize: CGFloat = 15

    // keep a point inside the map image
    private func clampedToMap(_ point: CGPoint) -> CGPoint {
        let bounds = imageFrame.insetBy(dx: iconHalfSize, dy: iconHalfSize)
        // image not loaded yet (or smaller than an icon): don't clamp
        guard !bounds.isNull, bounds.width > 0, bounds.height > 0 else { return point }
        return CGPoint(
            x: min(max(point.x, bounds.minX), bounds.maxX),
            y: min(max(point.y, bounds.minY), bounds.maxY)
        )
    }

    // saved map position (fraction of the image) -> point on screen
    private func screenPoint(for coordinates: Coordinates) -> CGPoint {
        if coordinates.isLegacyPoints {
            // saved before the switch to fractions: it's already a screen point.
            // it gets saved as a fraction the next time someone moves it.
            return clampedToMap(CGPoint(x: coordinates.x, y: coordinates.y))
        }
        return clampedToMap(CGPoint(
            x: imageFrame.minX + coordinates.x * imageFrame.width,
            y: imageFrame.minY + coordinates.y * imageFrame.height
        ))
    }

    // point on screen -> map position to save (fraction of the image)
    private func mapFraction(for point: CGPoint) -> Coordinates {
        guard imageFrame.width > 0, imageFrame.height > 0 else {
            return Coordinates(x: 0.5, y: 0.5)
        }
        return Coordinates(
            x: min(max((point.x - imageFrame.minX) / imageFrame.width, 0), 1),
            y: min(max((point.y - imageFrame.minY) / imageFrame.height, 0), 1)
        )
    }

    // move this stuff into view model

    var body: some View {

        NavigationView {

            VStack {

                if viewModel.isUploading {
                    ProgressView("Uploading map...")
                }

                if let error = viewModel.uploadError {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                        .padding(.horizontal)
                }

                if let imgurl = viewModel.currentStory?.mapImageURL, let url = URL(string: imgurl) {

                    ZStack {

                        MapImageView(url: url) { frame in
                            imageFrame = frame
                        }

                        // positions are fractions of the image, so wait until we know where it is
                        if imageFrame.width > 0 {
                        ForEach(viewModel.mapItems, id: \.iconID) { item in

                                // uploaded icon, or a default symbol if there isn't one
                                MapIconView(url: URL(string: viewModel.getIcon(type: item.type, id: item.iconID)), type: item.type)
                                    .grayscale(viewModel.isDead(item: item) ? 1 : 0) // dead: gray until revived
                                    .position(dragPositions[item.iconID] ?? screenPoint(for: item.coordinates))
                                    .gesture(
                                        DragGesture()
                                            .onChanged { value in
                                                // just move it on screen while dragging
                                                dragPositions[item.iconID] = clampedToMap(value.location)
                                            } // gesture onchange
                                            .onEnded { value in
                                                // save the final position once
                                                var moved = item
                                                moved.coordinates = mapFraction(for: clampedToMap(value.location))
                                                viewModel.updatePosition(item: moved)
                                                dragPositions[item.iconID] = nil
                                            } // gesture onended
                                    ) // gesture

                        } // foreach
                        } // image loaded condition

                    } // zstack
                    .coordinateSpace(.named("map"))

                } // map img already there condition

                else if !viewModel.isUploading {

                    Text("Please upload a map image")

                }

            } // vstack
            .navigationBarItems(
                
                leading: Button(action: {
                    showInfo = true
                }
                               ) {
                                   Image(systemName: "info.circle")
                               },
                trailing:
                    MapImgPicker { mapImg in
                        viewModel.updateStoryMapImg(image: mapImg)
                }
            )
            .sheet(isPresented: $showInfo) {
                InfoView()
            }
            .onAppear {
                //viewModel.observe()
                viewModel.refreshMapItems()
            }
            .onDisappear {
                //viewModel.stopObserve()
            }
            //.onAppear {
            //}
            
        } // nav view
        
    } // view
    
}

// a map item's icon: the uploaded image if there is one, otherwise a default symbol
// (a pin for places, a person for characters) so items without an icon still show up
struct MapIconView: View {

    let url: URL?
    let type: String

    var body: some View {
        if let url = url {
            IconView(url: url)
        } else {
            Image(systemName: type == MapItemType.place.rawValue ? "mappin.circle.fill" : "person.crop.circle.fill")
                .resizable()
                .scaledToFit()
                .foregroundColor(type == MapItemType.place.rawValue ? .red : .blue)
                .background(Circle().fill(.white)) // readable on any map image
                .frame(width: 30, height: 30)
        }
    }

}

struct DraggableIcon: Identifiable {
    let id = UUID()
    var view: AnyView
    var position: CGPoint
}
