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

    private var cameras: [WhatWillBeRecorded.Camera] { model.whatWillBeRecorded?.cameras.filter(\.isRecorded) ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Calibrate cameras").font(.title2)
            Text("""
                Point every camera at a screen so that it sees the screen's light change. \
                The screens flash white and the speaker clicks for about 20 seconds: keep quiet meanwhile. \
                A built-in camera cannot see its own screen and stays not calibrated.
                """)
                .fixedSize(horizontal: false, vertical: true)
            if previewing {
                HStack(spacing: 12) {
                    ForEach(cameras, id: \.uniqueID) { camera in
                        VStack {
                            CameraPreview(uniqueID: camera.uniqueID).frame(width: 240, height: 135).background(.black)
                            Text(camera.source.text).font(.caption)
                        }
                    }
                }
            }
            if model.isCalibrating { ProgressView("Calibrating…") }
            if let result { Text(result).textSelection(.enabled).font(.body.monospaced()) }
            HStack {
                Spacer()
                Button(result == nil ? "Cancel" : "Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(!previewing && result == nil)
                if result == nil {
                    Button("Calibrate") {
                        // The previews let go of the cameras before the calibration run opens them.
                        previewing = false
                        Task {
                            try? await Task.sleep(for: .milliseconds(500))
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
        .frame(minWidth: 520)
    }
}

/// One camera's live picture; the session stops when the view goes, so the calibration run can open the camera.
private struct CameraPreview: NSViewRepresentable {
    let uniqueID: String

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        let session = AVCaptureSession()
        if let device = AVCaptureDevice(uniqueID: uniqueID), let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)
        }
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspect
        view.layer = layer
        context.coordinator.session = session
        nonisolated(unsafe) let starting = session
        DispatchQueue.global(qos: .userInitiated).async { starting.startRunning() }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        coordinator.session?.stopRunning()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var session: AVCaptureSession?
    }
}
