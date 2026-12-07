import AVFoundation
import RecorderCore
import RecorderLogic
import Synchronization
import SwiftUI

/// The calibration wizard (D94), reached from the start window only: its
/// opening starts the calibration run's recording, which keeps rolling into
/// the calibration; a live picture of each recorded camera, as that
/// recording captures it, to aim it, then the signals and the
/// run's result. Closing it ends the run.
struct CalibrationWizard: View {
    let model: StartModel
    @Environment(\.dismiss) private var dismiss
    @State private var previewing = true
    @State private var previews = CameraPreviews()

    /// The recorded cameras: those the recording opens in a format.
    private var cameras: [WhatWillBeRecorded.Camera] {
        model.whatWillBeRecorded?.cameras.filter { $0.format != nil } ?? []
    }

    var body: some View {
        let result = model.calibrationResult
        VStack(alignment: .leading, spacing: 16) {
            Text("Full calibration").font(.title2)
            Text("""
                Full calibration is an optional upgrade to the basic sync every recording has: it measures the delays of the \
                cameras, the audio inputs and the system audio, and applies them in the files. A source it cannot measure stays \
                as it was: on basic sync, or on the value measured earlier.
                """)
                .fixedSize(horizontal: false, vertical: true)
            Text("""
                Point the cameras at you or at a screen, as you would for a recording (a camera that can't see a screen: hold a white sheet of paper close in front of it, lit by the screen). The screens will flash white about ten \
                times over 20 seconds, each time with a short beep. Please stay quiet while it runs. If a camera saw no flash, \
                hold a white sheet of paper in front of it and calibrate again.
                """)
                .fixedSize(horizontal: false, vertical: true)
            if previewing && result == nil {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                    ForEach(cameras, id: \.uniqueID) { camera in
                        VStack {
                            // Shown from its first frame on: the format's shape can differ from the picture's (a camera
                            // the recording turns), which drew a tall black box around a wide picture.
                            if let size = previews.sizes[camera.uniqueID] {
                                CameraPreview(layer: previews.layer(for: camera.uniqueID))
                                    .aspectRatio(size.width / size.height, contentMode: .fit)
                                    .background(.black)
                            } else {
                                ProgressView().frame(maxWidth: .infinity, minHeight: 80)
                            }
                            Text(camera.source.text).font(.caption)
                        }
                    }
                }
            }
            if result == nil {
                // The run's problems as they come, also during a long preview.
                lines(model.calibrationProblems)
                if !previewing {
                    ProgressView(model.isMeasuring ? "Measuring the delays…" : "Calibrating…").frame(maxWidth: .infinity)
                }
            }
            if let result {
                if !result.rows.isEmpty { CalibrationResultTable(rows: result.rows) }
                lines(result.lines)
                if let folder = result.keptFolder {
                    Text(keptFolderLine(folder))
                        .environment(\.openURL, OpenURLAction { _ in
                            openInFinder(folder, named: "the calibration run's folder")
                            return .handled
                        })
                        .help("Open in Finder")
                        .fixedSize(horizontal: false, vertical: true)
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
                        previews.stopShowing()
                        Task { await model.calibrate() }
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
        .onAppear { model.openCalibration(cameraFrameTap: previews.show) }
        .onDisappear { Task { await model.closeCalibration() } }
    }

    private func lines(_ lines: [String]) -> some View {
        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
            Text(line).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func keptFolderLine(_ folder: URL) -> AttributedString {
        var path = AttributedString(folder.path(percentEncoded: false))
        path.link = folder
        return AttributedString("\(CalibrationRun.keptFolderText) ") + path
    }
}

/// What the wizard shows after a calibration run: the result's rows, and lines: the error of a run that failed as a
/// whole, why it stopped by itself, or the run's problems; and the run's folder when it was kept (`msr --debug`).
struct CalibrationWizardResult: Equatable {
    var rows: [CalibrationResultRow] = []
    var lines: [String] = []
    var keptFolder: URL?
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
/// frame, which gives its preview's shape. Once the signals start, the previews are gone and no frame is shown.
@MainActor
@Observable
final class CameraPreviews {
    private(set) var sizes: [String: CGSize] = [:]
    @ObservationIgnored private var layers: [String: AVSampleBufferDisplayLayer] = [:]
    /// The cameras whose layer failed, told once each.
    @ObservationIgnored private var failed: Set<String> = []
    /// The cameras with a frame on its way to the main actor: their next frames are dropped until it is shown, so a
    /// busy main actor never holds more than one frame of a camera, which its capture needs back.
    @ObservationIgnored private nonisolated let inFlight = Mutex<Set<String>>([])
    @ObservationIgnored private nonisolated let isShowing = Mutex(true)

    func layer(for uniqueID: String) -> AVSampleBufferDisplayLayer {
        if let layer = layers[uniqueID] { return layer }
        let layer = AVSampleBufferDisplayLayer()
        layer.videoGravity = .resizeAspect
        layers[uniqueID] = layer
        return layer
    }

    /// Calibrate: the frames that still come are dropped.
    func stopShowing() {
        isShowing.withLock { $0 = false }
    }

    /// A camera's frame, on its capture's queue.
    nonisolated func show(_ uniqueID: String, _ frame: CMSampleBuffer) {
        guard isShowing.withLock({ $0 }), inFlight.withLock({ $0.insert(uniqueID).inserted }) else { return }
        // Only read from here on, by the layer, as by the capture.
        nonisolated(unsafe) let frame = frame
        Task { @MainActor in
            inFlight.withLock { _ = $0.remove(uniqueID) }
            guard isShowing.withLock({ $0 }) else { return }
            let renderer = layer(for: uniqueID).sampleBufferRenderer
            if renderer.status == .failed {
                if failed.insert(uniqueID).inserted {
                    RecorderLog.error(
                        "The camera preview of camera \(uniqueID) failed: \(renderer.error.map { ErrorDetail($0).text } ?? "no error given")",
                        category: "calibration")
                }
                renderer.flush()
            }
            if renderer.isReadyForMoreMediaData { renderer.enqueue(frame) }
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
