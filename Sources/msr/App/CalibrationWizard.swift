import AVFoundation
import RecorderCore
import RecorderLogic
import SwiftUI

/// The calibration wizard (D94), reached from the start window only: a live
/// picture of each recorded camera to point it at a screen, then one
/// calibration run and its result.
struct CalibrationWizard: View {
    let model: StartModel
    @Environment(\.dismiss) private var dismiss
    @State private var result: CalibrationWizardResult?
    @State private var previewing = true
    @State private var previews = CameraPreviews()

    /// The recorded cameras with the format the recording opens each in.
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
                Turn each camera so it can see a screen. A laptop's own camera sees the screen's reflection: turn the \
                brightness up and hold something light, like a sheet of paper, in front of you. The screens then flash white \
                for about 20 seconds, with a short sound each time. Please stay quiet while it runs.
                """)
                .fixedSize(horizontal: false, vertical: true)
            if previewing {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                    ForEach(cameras, id: \.camera.uniqueID) { camera, format in
                        VStack {
                            CameraPreview(session: previews.session(for: camera.uniqueID, format: camera.isRunningElsewhere ? nil : format))
                                .aspectRatio(CGFloat(format.size.width) / CGFloat(format.size.height), contentMode: .fit)
                                .background(.black)
                            Text(camera.source.text).font(.caption)
                        }
                    }
                }
            }
            if model.isCalibrating { ProgressView(model.isMeasuring ? "Measuring the delays…" : "Calibrating…") }
            if let result {
                if !result.rows.isEmpty { CalibrationResultTable(rows: result.rows) }
                ForEach(Array(result.lines.enumerated()), id: \.offset) { _, line in
                    Text(line).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Spacer()
                Button(result == nil ? "Cancel" : "Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(!previewing && result == nil)
                if result == nil {
                    Button("Calibrate") {
                        previewing = false
                        Task {
                            // The previews let go of the cameras before the calibration run opens them.
                            await previews.stop()
                            result = await model.calibrate()
                        }
                    }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!previewing || model.readyCheck?.isReady != true)
                }
            }
        }
        .padding(TableLayout.windowPadding)
        // A fixed width: a long result wraps instead of widening the start window.
        .frame(width: 680)
        .onDisappear { Task { await previews.stop() } }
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

/// The wizard's camera sessions, started and stopped in order on one queue, as `startRunning` and `stopRunning` block.
@MainActor
private final class CameraPreviews {
    private var sessions: [String: AVCaptureSession] = [:]
    private let queue = DispatchQueue(label: "calibration previews")

    /// The session opens the camera as the recording does: in `format`, so the calibration run finds it in that format,
    /// or, with a nil `format` (a camera another app uses), as it is.
    func session(for uniqueID: String, format: CameraFormat?) -> AVCaptureSession {
        if let session = sessions[uniqueID] { return session }
        let session = AVCaptureSession()
        do {
            guard let device = AVCaptureDevice(uniqueID: uniqueID) else { throw PreviewError(errorDescription: "the camera is gone") }
            let input = try AVCaptureDeviceInput(device: device)
            let deviceFormat = try format.map { try recordingDeviceFormat($0, of: device) }
            guard session.canAddInput(input) else { throw PreviewError(errorDescription: "the capture session does not take the camera") }
            session.beginConfiguration()
            session.addInput(input)
            defer { session.commitConfiguration() }
            _ = try deviceFormat.map { try setRecordingFormat($0, of: device) }
        } catch {
            RecorderLog.error("The preview of camera \(uniqueID) cannot open: \(ErrorDetail(error).text)", category: "calibration")
        }
        sessions[uniqueID] = session
        nonisolated(unsafe) let starting = session
        queue.async { starting.startRunning() }
        return session
    }

    /// Returns once every session has stopped.
    func stop() async {
        nonisolated(unsafe) let stopping = Array(sessions.values)
        sessions = [:]
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            queue.async {
                stopping.forEach { $0.stopRunning() }
                done.resume()
            }
        }
    }
}

private struct PreviewError: LocalizedError {
    let errorDescription: String?
}

/// One camera's live picture.
private struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspect
        view.layer = layer
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
