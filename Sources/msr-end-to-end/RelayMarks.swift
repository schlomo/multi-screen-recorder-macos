import ArgumentParser
import CoreAudio
import EndToEndLogic
import Foundation

/// The relay's marks, a process of its own for each calibration run: plays `count` short clicks on the default
/// output, `spacing` apart, each from the first frame at or after its time by the output's own time stamps, and
/// prints each one's time in seconds of host time, so the driver measures how much later the audio relay's tap stamps
/// what it hears (`TapOffset`). Another process than the driver's, as the relay's tap leaves the driver's own sound out.
struct RelayMarks: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "marks",
        abstract: "The relay's marks: plays a few clicks on the default output and prints when the output played each.")

    static let count = 4
    static let spacing = 0.25
    static let length = 48

    func run() throws {
        guard let output = CoreAudioDevices.defaultDevice(input: false), let rate = CoreAudioDevices.sampleRate(output) else {
            throw DriverError("there is no default output device for the relay's marks")
        }
        let marks = Marks(first: Self.seconds(AudioGetCurrentHostTime()) + 0.3)
        var proc: AudioDeviceIOProcID?
        try CoreAudioDevices.check(AudioDeviceCreateIOProcIDWithBlock(&proc, output, nil) { _, _, _, buffers, time in
            let outputs = UnsafeMutableAudioBufferListPointer(buffers)
            guard let first = outputs.first, first.mNumberChannels > 0, time.pointee.mFlags.contains(.hostTimeValid) else { return }
            let start = Self.seconds(time.pointee.mHostTime)
            for frame in 0..<Int(first.mDataByteSize) / MemoryLayout<Float>.size / Int(first.mNumberChannels) {
                let value: Float = marks.sample(at: start + Double(frame) / rate) ? 0.9 : 0
                for buffer in outputs {
                    let width = Int(buffer.mNumberChannels)
                    for channel in 0..<width { buffer.mData?.assumingMemoryBound(to: Float.self)[frame * width + channel] = value }
                }
            }
        }, "make the relay's marks' I/O cycle")
        guard let proc else { throw DriverError("Core Audio gave the relay's marks no I/O cycle") }
        try CoreAudioDevices.check(AudioDeviceStart(output, proc), "start the relay's marks")
        Thread.sleep(forTimeInterval: 0.3 + Double(Self.count) * Self.spacing + 0.2)
        AudioDeviceStop(output, proc)
        AudioDeviceDestroyIOProcID(output, proc)
        let played = marks.played
        guard played.count == Self.count else { throw DriverError("the output played \(played.count) of \(Self.count) marks") }
        print(played.map { String(format: "%.6f", $0) }.joined(separator: "\n"))
    }

    private static func seconds(_ hostTime: UInt64) -> Double { Double(AudioConvertHostTimeToNanos(hostTime)) / 1e9 }
}

/// The marks' state, touched by the output's I/O cycle only until it stops.
private final class Marks: @unchecked Sendable {
    private var next: Double
    private var left = 0
    private(set) var played: [Double] = []

    init(first: Double) {
        next = first
        played.reserveCapacity(RelayMarks.count)
    }

    /// Whether the frame played at `time` is part of a mark.
    func sample(at time: Double) -> Bool {
        if left > 0 {
            left -= 1
            return true
        }
        guard time >= next, played.count < RelayMarks.count else { return false }
        played.append(time)
        next += RelayMarks.spacing
        left = RelayMarks.length - 1
        return true
    }
}
