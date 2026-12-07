import AVFoundation
import Testing
@testable import RecorderCore
import RecorderLogic

struct CameraCaptureTests {
    private let stop: Int64 = 40_000_000_000
    private let delay: Int64 = 300_000_000

    /// A camera not on full calibration runs on until its frame of the last tick's middle, half a tick after the stop
    /// moment at most, came, plus the margin: stopped at Stop, its last tick showed the frame before (a repeat) in the
    /// end-to-end `camera` scenario on 0f01376.
    @Test func anUncalibratedCameraRunsOnUntilItsFrameOfTheLastTicksMiddleCameAndTheMargin() {
        let margin = RecorderValues.cameraEndMargin.nanoseconds
        #expect(CameraCapture.runOnWait(endAt: stop, pictureDelay: 0, now: stop) == TickGrid.recording.halfTick + margin)
    }

    /// A camera on full calibration runs on until its picture of the last tick's middle came, half a tick after the
    /// stop moment at most, plus the margin.
    @Test func aCalibratedCameraRunsOnUntilItsPictureOfTheLastTicksMiddleCameAndTheMargin() {
        let margin = RecorderValues.cameraEndMargin.nanoseconds
        let halfTick = TickGrid.recording.halfTick
        #expect(CameraCapture.runOnWait(endAt: stop, pictureDelay: delay, now: stop) == halfTick + delay + margin)
        #expect(CameraCapture.runOnWait(endAt: stop, pictureDelay: delay, now: stop + 100_000_000) == halfTick + delay + margin - 100_000_000)
        #expect(CameraCapture.runOnWait(endAt: stop, pictureDelay: delay, now: stop + halfTick + delay + margin + 1) == 0)
    }

    /// A camera's frames that come while its queue is busy, as when its file's writer is made, are queued, not
    /// discarded: a discarded one left its tick the frame before (a repeat) and the next a gap, in the end-to-end
    /// `camera` scenario of 2026-12-04.
    @Test func aCamerasOutputKeepsFramesThatComeWhileItsQueueIsBusy() {
        let output = CameraSource.videoOutput(frameSize: FrameSize(width: 1280, height: 720))
        #expect(!output.alwaysDiscardsLateVideoFrames)
    }
}
