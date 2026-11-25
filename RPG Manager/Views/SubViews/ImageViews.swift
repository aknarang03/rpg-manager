//
//  IconView.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 12/14/24.
//

import SwiftUI

struct IconView: View {
    
    let url: URL

    // AsyncImage never retries on its own. its download also gets cancelled when the view
    // isn't on screen, e.g. adding a character to the map from the Characters tab builds the
    // icon in the hidden Map tab. so: retry, and treat "cancelled" as "try again when visible".
    // bumping attempt gives AsyncImage a new identity, which starts a fresh download.
    @State private var attempt = 0
    @State private var failures = 0      // real failures (not cancellations)
    @State private var cancellations = 0 // safety cap so this can never loop forever
    private let maxRetries = 3
    private let maxCancellations = 20

    var body: some View {

        // using phases so a failed download shows a fallback instead of spinning forever
        AsyncImage(url: url) { phase in
            switch phase {
            case .empty:
                ProgressView()
                    .frame(width: 30, height: 30)
            case .success(let image):
                image.resizable()
                    .scaledToFit()
                    .frame(width: 30, height: 30)
            case .failure(let error):
                let wasCancelled = (error as? URLError)?.code == .cancelled
                if (wasCancelled && cancellations < maxCancellations) || (!wasCancelled && failures < maxRetries) {
                    // keep showing the spinner and try again shortly
                    ProgressView()
                        .frame(width: 30, height: 30)
                        .task {
                            // .task only runs while the view is on screen, and is cancelled when
                            // it goes off screen. if that happens during the wait, stop here:
                            // the task runs again (and retries) once the view is visible.
                            do {
                                try await Task.sleep(for: .milliseconds(wasCancelled ? 100 : 300 * (failures + 1)))
                            } catch {
                                return
                            }
                            if wasCancelled {
                                cancellations += 1
                            } else {
                                failures += 1
                                print("icon failed to load (attempt \(failures)), retrying: \(error.localizedDescription)")
                            }
                            attempt += 1
                        }
                } else {
                    // gave up: show a fallback
                    Image(systemName: "exclamationmark.circle")
                        .resizable()
                        .scaledToFit()
                        .foregroundColor(.secondary)
                        .frame(width: 30, height: 30)
                        .onAppear { print("icon gave up loading (\(failures) failures, \(cancellations) cancellations) (\(url.absoluteString)): \(error)") }
                }
            @unknown default:
                EmptyView()
            }
        }
        .id(attempt) // new id = fresh AsyncImage = new download

    }
    
}

struct MapImageView: View {
    
    let url: URL

    // reports where the image is actually drawn, in the "map" coordinate space.
    // (scaledToFit can leave empty bands around the image, so this is smaller than the view)
    var onImageFrame: (CGRect) -> Void = { _ in }

    var body: some View {

        // using phases so a failed download shows an error instead of spinning forever
        AsyncImage(url: url) { phase in
            switch phase {
            case .empty:
                ProgressView()
            case .success(let image):
                image.resizable()
                    .scaledToFit()
                    // measured before .frame below, so it's the image itself, not the padding around it
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .named("map"))
                    } action: { frame in
                        onImageFrame(frame)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failure(let error):
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                    Text("Couldn't load the map image")
                    Text(error.localizedDescription)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .onAppear { print("map image failed to load: \(error.localizedDescription)") }
            @unknown default:
                EmptyView()
            }
        }

    }

}
