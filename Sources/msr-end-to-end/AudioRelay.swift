import AudioToolbox
import CoreAudio
import EndToEndLogic
import Foundation
import Synchronization

/// The audio relay, the audio twin of the test camera's feed (docs/design/vm-test-devices.md):
/// the VM has no microphone, so the driver takes the system audio through a Core Audio tap and plays it, delayed,
/// scaled and with noise (`AudioRelayLine`), into the loopback device, whose input the recorder records as a
/// microphone; the clicks it relays come from the flash helper, another process. The tap is read through a private
/// aggregate device of the default output and the tap, the loopback device written by an I/O cycle of its own: an
/// aggregate holding the loopback device put the relayed sound into the recorded system audio (tried 2026-12-04).
/// The delay is by the two devices' time stamps, so it holds whatever their latencies.
final class AudioRelay {
    private let tap: AudioObjectID
    private let aggregate: AudioObjectID
    private let loopback: AudioObjectID
    private var procs: [(device: AudioObjectID, proc: AudioDeviceIOProcID)] = []
    private let line: LineBox

    init(delay: Double, effect: MicrophoneEffect, seed: UInt64) throws {
        guard let loopback = CoreAudioDevices.device(uid: Machine.loopbackUID), let rate = CoreAudioDevices.sampleRate(loopback) else {
            throw DriverError("the loopback device \(Machine.loopbackName) is missing")
        }
        guard let output = CoreAudioDevices.defaultDevice(input: false), let outputUID = CoreAudioDevices.uid(output) else {
            throw DriverError("there is no default output device for the audio relay's tap")
        }
        self.loopback = loopback
        line = LineBox(AudioRelayLine(delay: delay, sampleRate: rate, gain: effect.gain, noise: effect.noise, seed: seed))

        // The driver's own sound left out: the relay's output to the loopback device would come round again.
        var pid = getpid()
        var ownProcess = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = CoreAudioDevices.address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        try CoreAudioDevices.check(AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &ownProcess),
            "find the driver's own audio process")
        guard ownProcess != kAudioObjectUnknown else {
            throw DriverError("Core Audio has no audio process for the driver (pid \(pid)), so its own sound cannot be left out of the tap")
        }
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [ownProcess])
        description.name = "MSR end-to-end audio relay"
        description.isPrivate = true
        description.muteBehavior = .unmuted
        var tap = AudioObjectID(kAudioObjectUnknown)
        try CoreAudioDevices.check(AudioHardwareCreateProcessTap(description, &tap), "make the system audio tap")
        self.tap = tap
        let settings: [String: Any] = [
            kAudioAggregateDeviceNameKey: "MSR end-to-end audio relay",
            kAudioAggregateDeviceUIDKey: Machine.aggregatePrefix + "audio-relay",
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
            kAudioAggregateDeviceTapAutoStartKey: true,
        ]
        var aggregate = AudioObjectID(kAudioObjectUnknown)
        let status = AudioHardwareCreateAggregateDevice(settings as CFDictionary, &aggregate)
        guard status == noErr else {
            AudioHardwareDestroyProcessTap(tap)
            throw DriverError("Core Audio could not make the audio relay's aggregate device: OSStatus \(status)")
        }
        self.aggregate = aggregate
        // The line counts samples at the loopback's rate on both sides: a tap at another rate would bend the delay.
        guard let tapRate = CoreAudioDevices.sampleRate(aggregate), tapRate == rate else {
            stop()
            throw DriverError("the audio relay's tap runs at \(CoreAudioDevices.sampleRate(aggregate).map { "\($0) Hz" } ?? "no rate"), the loopback device \(Machine.loopbackName) at \(rate) Hz")
        }
    }

    /// How often its devices' time stamps slipped, and the largest step (`AudioRelayLine.slips`).
    var slips: (count: Int, largest: Double) { line.mutex.withLock { ($0.slips, $0.largestSlip) } }

    /// Starts the count of slips again, so `slips` counts from here on.
    func resetSlips() { line.mutex.withLock { $0.resetSlips() } }

    /// When each loud sound the tap heard started (`AudioRelayLine.onsets`).
    var onsets: [Double] { line.mutex.withLock { $0.onsets } }

    /// When the relay wrote each onset's sound into the loopback device (`AudioRelayLine.copies`).
    var copies: [Double] { line.mutex.withLock { $0.copies } }

    func start() throws {
        let line = self.line
        try add(aggregate) { input, inputTime, _, _ in
            let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            guard let first = inputs.first, first.mNumberChannels > 0, let time = Self.seconds(inputTime) else { return }
            let frames = Int(first.mDataByteSize) / MemoryLayout<Float>.size / Int(first.mNumberChannels)
            withUnsafeTemporaryAllocation(of: Float.self, capacity: frames) { scratch in
                let mono = scratch.baseAddress!
                mono.initialize(repeating: 0, count: frames)
                // The aggregate's only input is the tap: every channel of it, mixed.
                let channels = inputs.reduce(0) { $0 + Int($1.mNumberChannels) }
                for buffer in inputs {
                    guard let samples = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                    let width = Int(buffer.mNumberChannels)
                    for frame in 0..<min(frames, Int(buffer.mDataByteSize) / MemoryLayout<Float>.size / max(width, 1)) {
                        for index in 0..<width { mono[frame] += samples[frame * width + index] / Float(channels) }
                    }
                }
                line.mutex.withLock { $0.write(mono, frames: frames, at: time) }
            }
        }
        try add(loopback) { _, _, output, outputTime in
            let outputs = UnsafeMutableAudioBufferListPointer(output)
            guard let first = outputs.first, first.mNumberChannels > 0, let time = Self.seconds(outputTime) else { return }
            let frames = Int(first.mDataByteSize) / MemoryLayout<Float>.size / Int(first.mNumberChannels)
            withUnsafeTemporaryAllocation(of: Float.self, capacity: frames) { scratch in
                let played = scratch.baseAddress!
                line.mutex.withLock { $0.read(played, frames: frames, at: time) }
                for buffer in outputs {
                    guard let samples = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                    let width = Int(buffer.mNumberChannels)
                    for frame in 0..<min(frames, Int(buffer.mDataByteSize) / MemoryLayout<Float>.size / max(width, 1)) {
                        for index in 0..<width { samples[frame * width + index] = played[frame] }
                    }
                }
            }
        }
    }

    private func add(_ device: AudioObjectID,
                     _ body: @escaping (UnsafePointer<AudioBufferList>, UnsafePointer<AudioTimeStamp>, UnsafeMutablePointer<AudioBufferList>,
                                        UnsafePointer<AudioTimeStamp>) -> Void) throws {
        var proc: AudioDeviceIOProcID?
        try CoreAudioDevices.check(AudioDeviceCreateIOProcIDWithBlock(&proc, device, nil) { _, input, inputTime, output, outputTime in
            body(input, inputTime, output, outputTime)
        }, "start the audio relay")
        guard let proc else { throw DriverError("Core Audio gave the audio relay no I/O cycle") }
        procs.append((device, proc))
        try CoreAudioDevices.check(AudioDeviceStart(device, proc), "start the audio relay's device")
    }

    /// A time stamp's host time in seconds; nil when it has none.
    private static func seconds(_ stamp: UnsafePointer<AudioTimeStamp>) -> Double? {
        guard stamp.pointee.mFlags.contains(.hostTimeValid) else { return nil }
        return Double(AudioConvertHostTimeToNanos(stamp.pointee.mHostTime)) / 1e9
    }

    func stop() {
        for (device, proc) in procs {
            AudioDeviceStop(device, proc)
            AudioDeviceDestroyIOProcID(device, proc)
        }
        procs = []
        AudioHardwareDestroyAggregateDevice(aggregate)
        AudioHardwareDestroyProcessTap(tap)
    }
}

/// The relay's line, shared with its I/O cycles.
private final class LineBox: Sendable {
    let mutex: Mutex<AudioRelayLine>
    init(_ line: AudioRelayLine) { mutex = Mutex(line) }
}
