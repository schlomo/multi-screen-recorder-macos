import AVFoundation
import RecorderLogic
import SwiftUI

/// The calibration wizard (D94), reached from the start window only: a live
/// picture of each recorded camera to point it at a screen, then one
/// calibration run and its result.
struct CalibrationWizard: View {
    let model: StartModel
    @Environment(\.dismiss) private var dismiss
    @State private var result: String?
    @State private var previewing = true
    @State private var previews = CameraPreviews()

    private var cameras: [WhatWillBeRecorded.Camera] { model.whatWillBeRecorded?.cameras.filter(\.isRecorded) ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Calibrate cameras").font(.title2)
            Text("""
                Point every camera at a screen so that it sees the screen's light change. \
                For about 20 seconds the screens flash white, each flash with a calibration tone from the speaker: keep quiet meanwhile. \
                A built-in camera cannot see its own screen and stays not calibrated.
                """)
                .fixedSize(horizontal: false, vertical: true)
            if previewing {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                    ForEach(cameras, id: \.uniqueID) { camera in
                        VStack {
                            CameraPreview(session: previews.session(for: camera.uniqueID)).aspectRatio(16 / 9, contentMode: .fit)
                                .background(.black)
                            Text(camera.source.text).font(.caption)
                        }
                    }
                }
            }
            if model.isCalibrating { ProgressView("Calibrating…") }
            if let result {
                Text(result).textSelection(.enabled).font(.body.monospaced()).fixedSize(horizontal: false, vertical: true)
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
        .frame(width: 520)
        .onDisappear { Task { await previews.stop() } }
    }
}

/// The wizard's camera sessions, started and stopped in order on one queue, as `startRunning` and `stopRunning` block.
@MainActor
private final class CameraPreviews {
    private var sessions: [String: AVCaptureSession] = [:]
    private let queue = DispatchQueue(label: "calibration previews")

    func session(for uniqueID: String) -> AVCaptureSession {
        if let session = sessions[uniqueID] { return session }
        let session = AVCaptureSession()
        if let device = AVCaptureDevice(uniqueID: uniqueID), let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)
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
