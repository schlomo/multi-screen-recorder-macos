import AVFoundation
import RecorderLogic

/// Reads a calibration run's files back (D94): a camera file's brightness per
/// region and frame and an audio file's sound, with their times in the file, each from
/// `from` seconds into the file on, so the wait before the countdown is not read.
enum CalibrationReader {
    /// Nanoseconds: the time `from` is read on, finer than any frame or sample.
    private static let startTimescale: CMTimeScale = 1_000_000_000

    /// Each frame's time in the file, seconds from its first frame, and the mean brightness from 0 to 1 of each of its
    /// regions (`CalibrationAnalysis.regionColumns` by `regionRows`, row by row from the top left), from every 8th
    /// pixel of every 8th row.
    @concurrent static func brightness(of url: URL, from: Double) async throws -> (times: [Double], regions: [[Double]]) {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { return ([], []) }
        let first = try await track.load(.timeRange).start
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: first + CMTime(seconds: from, preferredTimescale: startTimescale), end: .positiveInfinity)
        let output = AVAssetReaderTrackOutput(
            track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange])
        reader.add(output)
        return try await whileBlocking {
            guard reader.startReading() else { throw reader.error ?? CocoaError(.fileReadUnknown) }
            let columns = CalibrationAnalysis.regionColumns, rows = CalibrationAnalysis.regionRows
            var times: [Double] = []
            var regions: [[Double]] = []
            while let sample = output.copyNextSampleBuffer() {
                guard let picture = CMSampleBufferGetImageBuffer(sample) else { continue }
                CVPixelBufferLockBaseAddress(picture, .readOnly)
                defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
                guard let base = CVPixelBufferGetBaseAddressOfPlane(picture, 0) else { continue }
                let width = CVPixelBufferGetWidthOfPlane(picture, 0)
                let height = CVPixelBufferGetHeightOfPlane(picture, 0)
                let stride = CVPixelBufferGetBytesPerRowOfPlane(picture, 0)
                let bytes = base.assumingMemoryBound(to: UInt8.self)
                var sums = [Int](repeating: 0, count: columns * rows)
                var counts = sums
                for row in Swift.stride(from: 0, to: height, by: 8) {
                    let regionRow = row * rows / height * columns
                    for column in Swift.stride(from: 0, to: width, by: 8) {
                        let region = regionRow + column * columns / width
                        sums[region] += Int(bytes[row * stride + column])
                        counts[region] += 1
                    }
                }
                times.append((CMSampleBufferGetPresentationTimeStamp(sample) - first).seconds)
                regions.append(zip(sums, counts).map { Double($0) / Double(max($1, 1)) / 255 })
            }
            if reader.status == .failed { throw reader.error ?? CocoaError(.fileReadUnknown) }
            return (times, regions)
        }
    }

    /// The file's first audio track, its channels mixed to one, its sample rate and the position of the first sample
    /// read in the file.
    @concurrent static func sound(of url: URL, from: Double) async throws -> (samples: [Float], sampleRate: Double, firstSample: Int) {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { return ([], 48_000, 0) }
        let first = try await track.load(.timeRange).start
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: first + CMTime(seconds: from, preferredTimescale: startTimescale), end: .positiveInfinity)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false, AVNumberOfChannelsKey: 1,
        ])
        reader.add(output)
        return try await whileBlocking {
            guard reader.startReading() else { throw reader.error ?? CocoaError(.fileReadUnknown) }
            var samples: [Float] = []
            var sampleRate = 48_000.0
            var firstAt: CMTime?
            while let sample = output.copyNextSampleBuffer() {
                if firstAt == nil { firstAt = CMSampleBufferGetPresentationTimeStamp(sample) - first }
                if let format = CMSampleBufferGetFormatDescription(sample),
                   let description = CMAudioFormatDescriptionGetStreamBasicDescription(format) {
                    sampleRate = description.pointee.mSampleRate
                }
                guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
                let length = CMBlockBufferGetDataLength(block)
                var chunk = [Float](repeating: 0, count: length / MemoryLayout<Float>.size)
                chunk.withUnsafeMutableBytes { _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: $0.baseAddress!) }
                samples += chunk
            }
            if reader.status == .failed { throw reader.error ?? CocoaError(.fileReadUnknown) }
            return (samples, sampleRate, Int(((firstAt?.seconds ?? 0) * sampleRate).rounded()))
        }
    }

    /// Runs a read that blocks in `copyNextSampleBuffer` on a dispatch thread: on Swift's cooperative pool, as many such
    /// reads as there are cores held every thread of it and waited for ever, as AVFoundation's decoding needs one too.
    private static func whileBlocking<T: Sendable>(_ read: @escaping () throws -> T) async throws -> T {
        nonisolated(unsafe) let read = read
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { continuation.resume(with: Result { try read() }) }
        }
    }
}
