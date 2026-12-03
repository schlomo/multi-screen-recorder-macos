import AVFoundation
import Testing
@testable import msr

/// The wizard's camera previews show each camera's frames until Calibrate, when the previews are gone (D94).
@MainActor
@Suite struct CameraPreviewsTests {
    private func frame(width: Int, height: Int) throws -> CMSampleBuffer {
        var picture: CVPixelBuffer?
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &picture)
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: try #require(picture), formatDescriptionOut: &format)
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(
            allocator: nil, imageBuffer: try #require(picture), formatDescription: try #require(format), sampleTiming: &timing,
            sampleBufferOut: &sample)
        return try #require(sample)
    }

    @Test func aCamerasFramesShowUntilCalibrate() async throws {
        let previews = CameraPreviews()
        previews.show("Osmo", try frame(width: 32, height: 18))
        try await wait("the frame") { previews.sizes["Osmo"] != nil }
        #expect(previews.sizes["Osmo"] == CGSize(width: 32, height: 18))
        previews.stopShowing()
        previews.show("Osmo", try frame(width: 18, height: 32))
        previews.show("Brio", try frame(width: 32, height: 18))
        try await Task.sleep(for: .milliseconds(100))
        #expect(previews.sizes == ["Osmo": CGSize(width: 32, height: 18)])
    }
}
