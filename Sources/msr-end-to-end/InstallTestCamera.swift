import ArgumentParser
import EndToEndLogic
import Foundation
import SystemExtensions

/// Asks macOS to activate the test camera, the extension inside the app bundle this runs as
/// (`MSR Test Camera.app`, scripts/build-test-camera); scripts/end-to-end-vm/guest-install-test-camera runs it in the
/// VM's GUI session and then gives the approval a person's click would.
struct InstallTestCamera: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "install-test-camera",
        abstract: "Asks macOS to activate the test camera inside MSR Test Camera.app, which this must run as; ends once it waits for approval or is active.")

    static let extensionIdentifier = "org.schapiro.multiscreenrecorder.testcamera.extension"
    static let answerLimit = 90.0

    func run() throws {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            throw ValidationError("runs only as the main program of MSR Test Camera.app, not as \(Bundle.main.bundlePath)")
        }
        let answer = Answer()
        let request = OSSystemExtensionRequest.activationRequest(forExtensionWithIdentifier: Self.extensionIdentifier, queue: .main)
        request.delegate = answer
        OSSystemExtensionManager.shared.submitRequest(request)
        let deadline = Date().addingTimeInterval(Self.answerLimit)
        while answer.result == nil, Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        switch answer.result {
        case .success(let text): print("install-test-camera: \(text)")
        case .failure(let error): throw error
        case nil: throw DriverError("macOS gave no answer to the activation within \(Int(Self.answerLimit)) s")
        }
    }

    private final class Answer: NSObject, OSSystemExtensionRequestDelegate {
        var result: Result<String, DriverError>?

        func request(_ request: OSSystemExtensionRequest, actionForReplacingExtension existing: OSSystemExtensionProperties,
                     withExtension ext: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction { .replace }

        func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) { result = .success("waiting for approval") }

        func request(_ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result) {
            self.result = .success(result == .completed ? "active" : "active after a restart")
        }

        func request(_ request: OSSystemExtensionRequest, didFailWithError error: any Error) {
            let error = error as NSError
            result = .failure(DriverError("the activation failed: \(error.localizedDescription) (\(error.domain) \(error.code))"))
        }
    }
}
