import Foundation

/// A rectangle in pixels.
public struct PixelRect: Sendable, Equatable {
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// What the test camera's picture shows and where (docs/design/vm-test-devices.md): the VM's
/// screen as the camera sees it, landscape the whole screen, portrait its middle; in a frame of the other orientation
/// the picture is boxed between black bars across the long side, as a DJI Osmo Pocket delivers it (D76).
public enum CameraPicture {
    /// The part of the screen capture a camera held so sees: all of it, or its middle in 9:16, even-sized.
    public static func crop(holding: CameraHolding, capture: ScreenSize) -> PixelRect {
        switch holding {
        case .landscape: return PixelRect(x: 0, y: 0, width: capture.width, height: capture.height)
        case .portrait:
            let width = even(Double(capture.height) * 9 / 16)
            return PixelRect(x: even(Double(capture.width - width) / 2), y: 0, width: width, height: capture.height)
        }
    }

    /// Where the picture goes in a frame: the whole frame when the holding matches its orientation, else boxed in the
    /// middle at the turned aspect ratio, the bars equal.
    public static func place(holding: CameraHolding, frame: ScreenSize) -> PixelRect {
        let isLandscape = frame.width >= frame.height
        if isLandscape == (holding == .landscape) { return PixelRect(x: 0, y: 0, width: frame.width, height: frame.height) }
        if isLandscape {
            let width = even(Double(frame.height) * Double(frame.height) / Double(frame.width))
            return PixelRect(x: (frame.width - width) / 2, y: 0, width: width, height: frame.height)
        }
        let height = even(Double(frame.width) * Double(frame.width) / Double(frame.height))
        return PixelRect(x: 0, y: (frame.height - height) / 2, width: frame.width, height: height)
    }

    private static func even(_ value: Double) -> Int { Int((value / 2).rounded()) * 2 }

    /// The luma of black and white in video range, as the camera's 420v frames carry them.
    public static let black: UInt8 = 16
    public static let white: UInt8 = 235
    public static let neutralChroma: UInt8 = 128
}

/// One plane of a picture in memory: its first byte, its size in samples, the bytes from one row to the next and the
/// bytes per sample (1 for luma, 2 for 420v's interleaved chroma).
public struct Plane {
    public var base: UnsafeMutablePointer<UInt8>
    public var width: Int
    public var height: Int
    public var rowBytes: Int
    public var sampleBytes: Int

    public init(base: UnsafeMutablePointer<UInt8>, width: Int, height: Int, rowBytes: Int, sampleBytes: Int = 1) {
        self.base = base
        self.width = width
        self.height = height
        self.rowBytes = rowBytes
        self.sampleBytes = sampleBytes
    }

    /// Fills every sample with these bytes.
    public func fill(_ value: [UInt8]) {
        for y in 0..<height {
            let row = base + y * rowBytes
            for x in 0..<width { for byte in 0..<sampleBytes { row[x * sampleBytes + byte] = value[byte] } }
        }
    }

    /// Copies `crop` of `source` into `place` of this plane, scaled to the nearest sample; rectangles in this
    /// plane's samples.
    public func draw(_ source: Plane, crop: PixelRect, into place: PixelRect) {
        guard place.width > 0, place.height > 0 else { return }
        let columns = (0..<place.width).map { crop.x + $0 * crop.width / place.width }
        for y in 0..<place.height {
            let sourceRow = source.base + (crop.y + y * crop.height / place.height) * source.rowBytes
            let row = base + (place.y + y) * rowBytes + place.x * sampleBytes
            for (x, column) in columns.enumerated() {
                for byte in 0..<sampleBytes { row[x * sampleBytes + byte] = sourceRow[column * sampleBytes + byte] }
            }
        }
    }

    /// Sets a rectangle to one value (luma only).
    public func paint(_ rect: PixelRect, _ value: UInt8) {
        for y in max(0, rect.y)..<min(height, rect.y + rect.height) {
            let row = base + y * rowBytes
            for x in max(0, rect.x)..<min(width, rect.x + rect.width) { row[x] = value }
        }
    }
}

/// The frame counter the driver stamps into each picture it sends: the feed frame's number in binary, a row of white and
/// black blocks at the picture's top left, read back from the decoded camera file to find a repeated or missing frame.
public enum FrameCounter {
    public static let bits = 16
    public static let block = 24
    public static let margin = 24

    /// Where the counter's blocks lie for a picture placed at `place`.
    public static func strip(in place: PixelRect) -> PixelRect {
        PixelRect(x: place.x + margin, y: place.y + margin, width: bits * block, height: block)
    }

    public static func stamp(_ value: Int, into luma: Plane, place: PixelRect) {
        let strip = strip(in: place)
        for bit in 0..<bits {
            let on = (value >> (bits - 1 - bit)) & 1 == 1
            luma.paint(PixelRect(x: strip.x + bit * block, y: strip.y, width: block, height: block),
                       on ? CameraPicture.white : CameraPicture.black)
        }
    }

    /// The value from each block's mean luma, as ffmpeg gives the strip scaled to one sample per block.
    public static func read(_ blocks: [UInt8]) -> Int? {
        guard blocks.count == bits else { return nil }
        let middle = (Int(CameraPicture.black) + Int(CameraPicture.white)) / 2
        return blocks.reduce(0) { $0 << 1 | (Int($1) > middle ? 1 : 0) }
    }

    /// One line per frame whose counter is not one more than the frame before's: a repeated frame or a gap.
    /// `unsent`: the feed frames the feed did not send (their numbers, any size): a repeat or gap fully explained by
    /// those is the rig's, a detail line (`rig`) and no failure; anything else is a failure.
    public static func check(_ values: [Int?], file: String, unsent: Set<Int> = []) -> (failures: [String], rig: [String]) {
        let modulus = 1 << bits
        let unsent = Set(unsent.map { $0 % modulus })
        var failures: [String] = [], rig: [String] = []
        var repeats = 0
        for index in values.indices.dropFirst() {
            guard let value = values[index], let previous = values[index - 1] else {
                failures.append("\(file): frame \(index) has no readable counter")
                repeats = 0
                continue
            }
            if unsent.contains(value) {
                failures.append("\(file): frame \(index) shows feed frame \(value), which the feed's record says it did not send")
                repeats = 0
                continue
            }
            let step = (value - previous + modulus) % modulus
            repeats = step == 0 ? repeats + 1 : 0
            guard step != 1 else { continue }
            let line = "\(file): frame \(index) shows feed frame \(value) after \(previous), \(step == 0 ? "a repeat" : "a gap of \(step - 1)")"
            // The nth consecutive repeat waits for n feed frames, a gap for the ones it skips.
            let missing = (1...max(step == 0 ? repeats : step - 1, 1)).map { (previous + $0) % modulus }
            if missing.allSatisfy(unsent.contains) {
                rig.append(line + ": the rig's: the feed did not send feed frame" + (missing.count == 1 ? " " : "s ") + missing.map(String.init).joined(separator: ", "))
            } else {
                failures.append(line)
            }
        }
        return (failures, rig)
    }

    public static func failures(_ values: [Int?], file: String, unsent: Set<Int> = []) -> [String] {
        check(values, file: file, unsent: unsent).failures
    }

    /// The failure when the feed left too many of the feed frame numbers it spanned (`total`: those it sent, left unsent
    /// and skipped when it fell behind) unsent, more than `EndToEndValues.maxUnsentFeedFrameShare` of them, or spanned
    /// none: its record is too thin to judge the counter on; nil when enough. `unsent` is the set that excuses a repeat
    /// or gap, so it is the set bounded.
    public static func tooFewSent(unsent: Int, of total: Int) -> String? {
        guard total > 0, Double(unsent) <= Double(total) * EndToEndValues.maxUnsentFeedFrameShare else {
            return "too few frames sent: \(unsent) of \(total) feed frames unsent, more than \(String(format: "%g", EndToEndValues.maxUnsentFeedFrameShare * 100)) %"
        }
        return nil
    }
}
