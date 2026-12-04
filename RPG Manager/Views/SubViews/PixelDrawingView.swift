//
//  PixelDrawingView.swift
//  RPG Manager
//

import SwiftUI
import Photos

// palette button that opens the drawing screen. onSave gets the finished drawing,
// the same way IconPicker hands over a picked photo.
struct DrawIconButton: View {

    var onSave: (UIImage) -> Void

    @State private var showDrawing = false

    var body: some View {
        Button {
            showDrawing = true
        } label: {
            Image(systemName: "paintpalette")
                .font(.title2)
        }
        .accessibilityLabel("Draw icon")
        .sheet(isPresented: $showDrawing) {
            PixelDrawingView(onSave: onSave)
        }
    }

}

// a 30x30 pixel grid to draw an icon on
struct PixelDrawingView: View {

    var onSave: (UIImage) -> Void

    @Environment(\.dismiss) private var dismiss

    enum Tool {
        case pencil, eraser, fill
    }

    // a square on the grid
    struct Cell: Equatable {
        let col: Int
        let row: Int
    }

    static let gridSize = 30
    // each pixel becomes a block this many pixels wide in the saved image (30 * 10 = 300x300),
    // so the drawing stays sharp instead of blurry when it's shown scaled
    private static let exportScale = 10
    private static let maxUndo = 50

    static let presetColors: [Color] = [
        .black, .white,
        Color(red: 0.35, green: 0.35, blue: 0.35), Color(red: 0.7, green: 0.7, blue: 0.7),
        .red, .orange, .yellow,
        .green, Color(red: 0.0, green: 0.45, blue: 0.15),
        .blue, Color(red: 0.55, green: 0.8, blue: 1.0),
        .purple, .pink,
        Color(red: 0.45, green: 0.28, blue: 0.12), // brown
        Color(red: 0.98, green: 0.84, blue: 0.7),   // light skin
        Color(red: 0.6, green: 0.4, blue: 0.25)     // dark skin
    ]

    // one entry per pixel, row by row. nil = transparent
    @State private var pixels: [Color?] = Array(repeating: nil, count: gridSize * gridSize)
    @State private var currentColor: Color = .black
    @State private var tool: Tool = .pencil
    @State private var undoStack: [[Color?]] = []
    // the last cell painted in the current stroke, to fill in cells skipped by a fast drag
    @State private var lastCell: Cell? = nil
    @State private var strokeActive = false
    @State private var showClearConfirm = false

    private var isEmpty: Bool {
        pixels.allSatisfy { $0 == nil }
    }

    var body: some View {

        NavigationStack {

            VStack(spacing: 16) {

                grid
                    .padding(.horizontal)

                toolBar

                palette
                    .padding(.horizontal)

                Spacer()

            }
            .padding(.top)
            .navigationTitle("Draw Icon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(isEmpty)
                }
            }
            .alert("Clear the drawing?", isPresented: $showClearConfirm) {
                Button("Clear", role: .destructive) {
                    pushUndo()
                    pixels = Array(repeating: nil, count: Self.gridSize * Self.gridSize)
                }
                Button("Cancel", role: .cancel) {}
            }

        }

    }

    // MARK: grid

    private var grid: some View {

        GeometryReader { geo in

            let side = geo.size.width

            Canvas { context, size in
                let cell = size.width / CGFloat(Self.gridSize)

                for row in 0..<Self.gridSize {
                    for col in 0..<Self.gridSize {
                        let rect = CGRect(x: CGFloat(col) * cell, y: CGFloat(row) * cell, width: cell, height: cell)
                        if let color = pixels[row * Self.gridSize + col] {
                            context.fill(Path(rect), with: .color(color))
                        } else {
                            // checkerboard shows which pixels are transparent
                            let light = (row + col) % 2 == 0
                            context.fill(Path(rect), with: .color(Color(white: light ? 0.95 : 0.85)))
                        }
                    }
                }

                // faint grid lines
                var lines = Path()
                for i in 0...Self.gridSize {
                    let p = CGFloat(i) * cell
                    lines.move(to: CGPoint(x: p, y: 0))
                    lines.addLine(to: CGPoint(x: p, y: size.height))
                    lines.move(to: CGPoint(x: 0, y: p))
                    lines.addLine(to: CGPoint(x: size.width, y: p))
                }
                context.stroke(lines, with: .color(.gray.opacity(0.25)), lineWidth: 0.5)
            }
            .contentShape(Rectangle())
            .gesture(
                // minimumDistance 0: a tap paints one pixel, a drag paints a line
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard let cell = cell(at: value.location, side: side) else { return }

                        if !strokeActive {
                            // save the grid once per stroke, so undo takes back a whole stroke
                            strokeActive = true
                            pushUndo()
                            if tool == .fill {
                                floodFill(from: cell)
                            }
                        }

                        if tool != .fill {
                            if let last = lastCell {
                                paintLine(from: last, to: cell)
                            } else {
                                paint(cell)
                            }
                            lastCell = cell
                        }
                    }
                    .onEnded { _ in
                        // nothing actually changed (e.g. filled with the same color): drop that undo step
                        if strokeActive, undoStack.last == pixels {
                            undoStack.removeLast()
                        }
                        strokeActive = false
                        lastCell = nil
                    }
            )
            .frame(width: side, height: side)

        }
        .aspectRatio(1, contentMode: .fit)

    }

    // MARK: tools

    private var toolBar: some View {

        HStack {
            Spacer()
            toolButton(.pencil, systemImage: "pencil", label: "Pencil")
            Spacer()
            toolButton(.eraser, systemImage: "eraser", label: "Eraser")
            Spacer()
            toolButton(.fill, systemImage: "drop.fill", label: "Fill")
            Spacer()
            Button {
                if let previous = undoStack.popLast() {
                    pixels = previous
                }
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .font(.title2)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Undo")
            .disabled(undoStack.isEmpty)
            Spacer()
            Button {
                showClearConfirm = true
            } label: {
                Image(systemName: "trash")
                    .font(.title2)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Clear")
            .disabled(isEmpty)
            Spacer()
        }

    }

    private func toolButton(_ buttonTool: Tool, systemImage: String, label: String) -> some View {
        Button {
            tool = buttonTool
        } label: {
            Image(systemName: systemImage)
                .font(.title2)
                .frame(width: 44, height: 44)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(tool == buttonTool ? Color.accentColor.opacity(0.2) : Color.clear)
                )
        }
        .accessibilityLabel(label)
        .accessibilityAddTraits(tool == buttonTool ? .isSelected : [])
    }

    // MARK: palette

    private var palette: some View {

        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 9), spacing: 10) {

            ForEach(Self.presetColors.indices, id: \.self) { index in
                let color = Self.presetColors[index]
                Circle()
                    .fill(color)
                    .frame(width: 28, height: 28)
                    .overlay(Circle().stroke(Color.gray.opacity(0.4), lineWidth: 1)) // so white shows up
                    .overlay(
                        Circle()
                            .stroke(Color.accentColor, lineWidth: 3)
                            .padding(-4)
                            .opacity(currentColor == color ? 1 : 0)
                    )
                    .onTapGesture { pick(color) }
                    .accessibilityAddTraits(.isButton)
            }

            // any other color
            ColorPicker("Custom color", selection: Binding(
                get: { currentColor },
                set: { pick($0) }
            ), supportsOpacity: false)
            .labelsHidden()

        }

    }

    private func pick(_ color: Color) {
        currentColor = color
        // picking a color means you want to paint with it
        if tool == .eraser {
            tool = .pencil
        }
    }

    // MARK: drawing

    private func cell(at point: CGPoint, side: CGFloat) -> Cell? {
        guard side > 0, point.x >= 0, point.y >= 0, point.x < side, point.y < side else { return nil }
        let cellSize = side / CGFloat(Self.gridSize)
        let col = min(Int(point.x / cellSize), Self.gridSize - 1)
        let row = min(Int(point.y / cellSize), Self.gridSize - 1)
        return Cell(col: col, row: row)
    }

    private func paint(_ cell: Cell) {
        let index = cell.row * Self.gridSize + cell.col
        let newValue: Color? = (tool == .eraser) ? nil : currentColor
        if pixels[index] != newValue {
            pixels[index] = newValue
        }
    }

    // paint every cell on the line between two cells (Bresenham), so a fast drag has no gaps
    private func paintLine(from start: Cell, to end: Cell) {
        var x = start.col
        var y = start.row
        let dx = abs(end.col - x)
        let dy = -abs(end.row - y)
        let stepX = x < end.col ? 1 : -1
        let stepY = y < end.row ? 1 : -1
        var error = dx + dy

        while true {
            paint(Cell(col: x, row: y))
            if x == end.col && y == end.row { break }
            let doubled = 2 * error
            if doubled >= dy {
                error += dy
                x += stepX
            }
            if doubled <= dx {
                error += dx
                y += stepY
            }
        }
    }

    // fill the connected area of the same color as the tapped cell
    private func floodFill(from start: Cell) {
        let startIndex = start.row * Self.gridSize + start.col
        let target = pixels[startIndex]
        let replacement: Color? = currentColor
        guard target != replacement else { return }

        var updated = pixels
        var stack = [start]
        while let cell = stack.popLast() {
            let index = cell.row * Self.gridSize + cell.col
            guard updated[index] == target else { continue }
            updated[index] = replacement
            if cell.col > 0 { stack.append(Cell(col: cell.col - 1, row: cell.row)) }
            if cell.col < Self.gridSize - 1 { stack.append(Cell(col: cell.col + 1, row: cell.row)) }
            if cell.row > 0 { stack.append(Cell(col: cell.col, row: cell.row - 1)) }
            if cell.row < Self.gridSize - 1 { stack.append(Cell(col: cell.col, row: cell.row + 1)) }
        }
        pixels = updated // one update instead of one per pixel
    }

    private func pushUndo() {
        undoStack.append(pixels)
        if undoStack.count > Self.maxUndo {
            undoStack.removeFirst()
        }
    }

    // MARK: saving

    // draw the grid into a PNG-ready image with a transparent background
    private func renderImage() -> UIImage {
        let scale = CGFloat(Self.exportScale)
        let side = CGFloat(Self.gridSize) * scale

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1      // exactly 300x300 pixels
        format.opaque = false // keep transparent pixels transparent

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { context in
            for row in 0..<Self.gridSize {
                for col in 0..<Self.gridSize {
                    guard let color = pixels[row * Self.gridSize + col] else { continue }
                    UIColor(color).setFill()
                    context.fill(CGRect(x: CGFloat(col) * scale, y: CGFloat(row) * scale, width: scale, height: scale))
                }
            }
        }
    }

    private func save() {
        let image = renderImage()
        onSave(image) // sets it as the icon, same as uploading one
        saveToPhotos(image)
        dismiss()
    }

    // also keep a copy in the photo library. saved as PNG data so transparency survives
    private func saveToPhotos(_ image: UIImage) {
        guard let data = image.pngData() else { return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                print("no permission to save the drawing to Photos")
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }) { success, error in
                if let error = error {
                    print("couldn't save the drawing to Photos: \(error.localizedDescription)")
                } else if success {
                    print("saved the drawing to Photos")
                }
            }
        }
    }

}
