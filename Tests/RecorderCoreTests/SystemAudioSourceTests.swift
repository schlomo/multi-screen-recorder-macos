import ScreenCaptureKit
import Testing
@testable import RecorderCore

@Suite struct SystemAudioSourceTests {
    /// The system audio hears our own sound too, which the calibration tones need (D94).
    @Test func theStreamCapturesAudioIncludingOurOwn() {
        let configuration = SystemAudioSource.configuration()
        #expect(configuration.capturesAudio)
        #expect(!configuration.excludesCurrentProcessAudio)
    }
}
