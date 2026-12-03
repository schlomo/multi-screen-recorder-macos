import AVFoundation
import RecorderCore
import RecorderLogic
import Synchronization
import SwiftUI

/// The calibration wizard (D94), reached from the start window only: its
/// opening starts the calibration run's recording, which keeps rolling into
/// the calibration; a live picture of each recorded camera, as that
/// recording captures it, to point it at a screen, then the signals and the
/// run's result. Closing it ends the run.
struct CalibrationWizard: View {
    let model: StartModel
    @Environment(\.dismiss) private var dismiss
    @State private var result: CalibrationWizardResult?
    @State private var previewing = true
    @State private var previews = CameraPreviews()

    /// The recorded cameras with the format the recording opens each in, the preview's shape until its first frame.
    private var cameras: [(camera: WhatWillBeRecorded.Camera, format: CameraFormat)] {
        model.whatWillBeRecorded?.cameras.compactMap { camera in camera.format.map { (camera, $0) } } ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Full calibration").font(.title2)
            Text("""
                Full calibration is an optional upgrade to the basic sync every recording has: it measures the delays of the \
                cameras, the audio inputs and the system audio, and applies them in the files. A source it cannot measure stays \
                as it was: on basic sync, or on the value measured earlier.
                """)
                .fixedSize(horizontal: false, vertical: true)
            Text("""
                Point each camera at a screen. If a camera faces you instead, hold a sheet of white paper in front of it, so \
                the paper catches the flashes. The screens will flash white about ten times over 20 seconds, each time with a \
                short beep. Please stay quiet while it runs.
                """)
                .fixedSize(horizontal: false, vertical: true)
            if previewing {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                    ForEach(cameras, id: \.camera.uniqueID) { camera, format in
                        let size = previews.sizes[camera.uniqueID] ?? CGSize(width: format.size.width, height: format.size.height)
                        VStack {
                            CameraPreview(layer: previews.layer(for: camera.uniqueID))
                                .aspectRatio(size.width / size.height, contentMode: .fit)
                                .background(.black)
                            Text(camera.source.text).font(.caption)
                        }
                    }
                }
            }
            if !previewing && result == nil { ProgressView(model.isMeasuring ? "Measuring the delays…" : "Calibrating…") }
            if let result {
                if !result.rows.isEmpty { CalibrationResultTable(rows: result.rows) }
                ForEach(Array(result.lines.enumerated()), id: \.offset) { _, line in
                    Text(line).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Spacer()
                // Cancel, or Escape, also during the countdown, which it ends.
                Button(result == nil ? "Cancel" : "Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(model.isMeasuring)
                if result == nil {
                    Button("Calibrate") {
                        previewing = false
                        Task { result = await model.calibrate() }
                    }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!previewing || !model.isCalibrating)
                }
            }
        }
        .padding(TableLayout.windowPadding)
        // A fixed width: a long result wraps instead of widening the start window.
        .frame(width: 680)
        .onAppear { result = model.openCalibration(cameraPreview: previews.show) }
        .onDisappear { Task { await model.closeCalibration() } }
    }
}

/// What the wizard shows after a calibration run: the result's rows, and lines: the error of a run that failed as a
/// whole, or the run's problems.
struct CalibrationWizardResult {
    var rows: [CalibrationResultRow] = []
    var lines: [String] = []
}

/// The calibration result in the start window's table style: a header, striped rows and a border (D94).
private struct CalibrationResultTable: View {
    let rows: [CalibrationResultRow]

    var body: some View {
        VStack(spacing: 0) {
            row(nil, CalibrationResultRow.columns)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .background(.quaternary.opacity(0.5))
            Divider()
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                self.row(row.source, row.cells).background(WhatWillBeRecordedView.stripe(index))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
    }

    /// Source takes the width the others leave; Result wraps within its width.
    private func row(_ source: SourceCell?, _ cells: [String]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: TableLayout.columnSpacing) {
            Group {
                if let source { SourceCellView(cell: source) } else { Text(cells[0]).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(TableLayout.calibrationColumnWidths.enumerated()), id: \.offset) { offset, width in
                Text(cells[offset + 1]).lineLimit(1).frame(width: width, alignment: .leading)
            }
            Text(cells[3])
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: TableLayout.calibrationResultWidth, alignment: .leading)
        }
        .monospacedDigit()
        .padding(.horizontal, TableLayout.cellPadding)
        .padding(.vertical, 3)
    }
}

/// The wizard's camera previews: each camera's frames as its capture in the calibration run's recording delivers them,
/// so a camera that the recording turns or restarts shows on, in a display layer per camera, and the size of its newest
/// frame, which gives its preview's shape.
@MainActor
@Observable
final class CameraPreviews {
    private(set) var sizes: [String: CGSize] = [:]
    @ObservationIgnored private var layers: [String: AVSampleBufferDisplayLayer] = [:]
    /// The cameras with a frame on its way to the main actor: their next frames are dropped until it is shown, so a
    /// busy main actor never holds more than one frame of a camera, which its capture needs back.
    @ObservationIgnored private nonisolated let inFlight = Mutex<Set<String>>([])

    func layer(for uniqueID: String) -> AVSampleBufferDisplayLayer {
        if let layer = layers[uniqueID] { return layer }
        let layer = AVSampleBufferDisplayLayer()
        layer.videoGravity = .resizeAspect
        layers[uniqueID] = layer
        return layer
    }

    /// A camera's frame, on its capture's queue.
    nonisolated func show(_ uniqueID: String, _ frame: CMSampleBuffer) {
        guard inFlight.withLock({ $0.insert(uniqueID).inserted }) else { return }
        // Only read from here on, by the layer, as by the capture.
        nonisolated(unsafe) let frame = frame
        Task { @MainActor in
            inFlight.withLock { _ = $0.remove(uniqueID) }
            let renderer = layer(for: uniqueID).sampleBufferRenderer
            if renderer.status == .failed { renderer.flush() }
            renderer.enqueue(frame)
            guard let picture = CMSampleBufferGetImageBuffer(frame) else { return }
            let size = CGSize(width: CVPixelBufferGetWidth(picture), height: CVPixelBufferGetHeight(picture))
            if sizes[uniqueID] != size { sizes[uniqueID] = size }
        }
    }
}

/// One camera's live picture.
private struct CameraPreview: NSViewRepresentable {
    let layer: AVSampleBufferDisplayLayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer = layer
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
