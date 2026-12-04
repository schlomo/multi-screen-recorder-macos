import Foundation

/// One file the recording manifest lists, as the end-to-end tests read it.
public struct ListedFile: Sendable, Equatable {
    public enum Source: Sendable, Equatable {
        case screen(uuid: String, name: String, frameSize: [Int], guideTracks: [String])
        case camera(uniqueID: String, name: String, frameSize: [Int], guideTracks: [String])
        case audioInput(uid: String, name: String, channels: Int)
        case systemAudio

        public var isAudio: Bool {
            switch self {
            case .screen, .camera: false
            case .audioInput, .systemAudio: true
            }
        }
        public var isAudioInput: Bool { if case .audioInput = self { true } else { false } }
    }

    /// The name events give its source: the screen's or the audio source's.
    public var sourceName: String {
        switch source {
        case .screen(_, let name, _, _), .camera(_, let name, _, _), .audioInput(_, let name, _): name
        case .systemAudio: ManifestCheck.systemAudioSource
        }
    }

    public var name: String
    public var source: Source
    /// The label the file name carries after its stamp (`Screen 3 - Desk Monitor`).
    public var label: String
    public var start: Double
    public var end: Double?
    public var timecode: String
    public var state: String
    /// `calibration`, `full` or `basic`, of a camera or audio file; nil for a screen file.
    public var calibration: String? = nil
    /// The delay its calibration applied: a camera file's `pictureDelay`, an audio input's `audioInputDelay`,
    /// the system audio's `systemAudioDelay`.
    public var delay: Double? = nil
}

/// The assertions on `recording.json`: each failure is one line.
public struct ManifestCheck {
    static let topLevelKeys: Set = ["app", "state", "started", "ended", "result", "cpu", "settings", "files", "events", "problems"]
    static let screenFileKeys: Set = [
        "name", "screen", "screenUUID", "frameSize", "start", "end", "timecode", "state", "guideTracks",
        "framesRepeatedForLateness",
    ]
    static let audioInputFileKeys: Set = [
        "name", "audioSource", "audioSourceUID", "channels", "start", "end", "timecode", "state", "clockDriftPpm",
        "clockDriftCorrection", "inputVolume", "audioInputDelay", "calibration", "delays",
    ]
    static let cameraFileKeys = screenFileKeys.subtracting(["screen", "screenUUID"])
        .union(["camera", "cameraUniqueID", "pictureDelay", "calibration"])
    static let systemAudioFileKeys = audioInputFileKeys.subtracting(["audioSourceUID", "inputVolume", "audioInputDelay"])
        .union(["systemAudioDelay"])
    static let systemAudioSource = "System audio"
    static let systemAudioLabel = "Audio 0 - System"
    /// The events that end a file by a failure (recorder.md, "Output on disk").
    static let failureEvents: Set = [
        "screen stream failed", "screen file writer failed", "disk full", "screen file writer fell behind",
        "screen shows another screen's picture", "audio input failed", "system audio failed",
        "audio file writer failed", "audio file writer fell behind",
        "camera stream failed", "camera stalled", "camera file writer fell behind", "camera file writer failed",
    ]

    public let expectation: ManifestExpectation
    public private(set) var failures: [String] = []
    /// The files listed, for the checks of the files themselves.
    public private(set) var files: [ListedFile] = []
    /// The recorder's notices that passed their own check, by their index
    /// among the virtual screens' events: the anchors of the starts after them.
    public private(set) var notices: [Int: Double] = [:]
    private var eventTimes: [Int: Double] = [:]
    /// Each virtual screen file's start after its anchor's settle time, in
    /// seconds, by its index among the expected files.
    public private(set) var startUps: [Int: Double] = [:]
    /// The recording's start, in seconds of the local day.
    public private(set) var started: Double?
    /// How long the recording ran from `started` to `ended`, when finalized.
    public private(set) var ranFor: Double?

    /// Checks the manifest against the expectation and the names of the
    /// files in the recording folder, `recording.json` and `recording.log` included.
    public init(manifest: JSONValue, folder: [String], expectation: ManifestExpectation) {
        self.expectation = expectation
        checkTopLevel(manifest)
        checkFiles(manifest["files"], folder: folder)
        checkVirtualScreens(manifest["events"])
        checkCameras(manifest["events"])
        checkPlayedAudioInputs(manifest["events"])
        checkFailureEvents(manifest["events"])
        checkSpan(manifest["events"])
    }

    private mutating func fail(_ text: String) { failures.append(text) }

    private mutating func checkTopLevel(_ manifest: JSONValue) {
        guard let keys = manifest.keys else {
            fail("recording.json does not hold an object")
            return
        }
        if keys != Self.topLevelKeys {
            fail("recording.json has the keys \(keys.sorted()), expected \(Self.topLevelKeys.sorted())")
        }
        expect(manifest["app"], .string(expectation.app), "app")
        expect(manifest["settings"], expectation.settings.json, "settings")
        started = manifest["started"]?.string.flatMap(TimeOfDay.seconds(ofTimestamp:))
        if started == nil { fail("started is \(manifest["started"] ?? .null), expected a local time with milliseconds and offset") }
        switch expectation.ending {
        case .finalized:
            expect(manifest["state"], .string("finalized"), "state")
            expect(manifest["result"], .string("ok"), "result")
            if let ended = manifest["ended"]?.string.flatMap(TimeOfDay.seconds(ofTimestamp:)) {
                if let started {
                    let ran = TimeOfDay.difference(ended, started)
                    ranFor = ran
                    if !expectation.endsAtTheStop(ran) {
                        fail("the recording ran \(Self.seconds(ran)) s from started to ended, expected \(expectation.stopBounds), from its stop to the finalize allowance after it")
                    }
                }
            } else {
                fail("ended is \(manifest["ended"] ?? .null), expected a local time with milliseconds and offset")
            }
            let cpu = manifest["cpu"]
            if cpu?.keys != ["averagePercent", "peakPercent"] || cpu?["averagePercent"]?.number == nil
                || cpu?["peakPercent"]?.number == nil {
                fail("cpu is \(cpu ?? .null), expected averagePercent and peakPercent")
            }
        case .killed:
            expect(manifest["state"], .string("recording"), "state after a kill")
            expect(manifest["ended"], .null, "ended after a kill")
            expect(manifest["result"], .null, "result after a kill")
            expect(manifest["cpu"], .null, "cpu after a kill")
        }
        if manifest["events"]?.array == nil { fail("events is not a list") }
        if let problems = manifest["problems"]?.array {
            for problem in problems where problem.keys != ["at", "problem", "error", "errorDetail"] {
                fail("a problem has the keys \(problem.keys?.sorted() ?? []), expected at, problem, error and errorDetail")
            }
        } else {
            fail("problems is not a list")
        }
    }

    private mutating func expect(_ value: JSONValue?, _ expected: JSONValue, _ what: String) {
        if value != expected { fail("\(what) is \(value ?? .null), expected \(expected)") }
    }

    // MARK: Files

    private mutating func checkFiles(_ list: JSONValue?, folder: [String]) {
        guard let entries = list?.array else {
            fail("files is not a list")
            return
        }
        files = entries.compactMap { listedFile($0) }
        let names = files.map(\.name)
        if Set(names).count != names.count { fail("files lists a name twice: \(names)") }
        let movies = Set(folder.filter {
            $0 != ReviewNames.manifest && $0 != ReviewNames.recordingLog && !$0.hasSuffix(".\(ReviewNames.timelineFileExtension)")
        })
        for document in [ReviewNames.manifest, ReviewNames.recordingLog] where !folder.contains(document) {
            fail("the recording folder has no \(document)")
        }
        for missing in movies.subtracting(names).sorted() { fail("\(missing) is in the recording folder but not in files") }
        for extra in Set(names).subtracting(movies).sorted() { fail("\(extra) is in files but not in the recording folder") }
        for file in files where !file.name.hasSuffix(".mov") { fail("\(file.name) is not a .mov") }
        if files.map(\.start) != files.map(\.start).sorted() { fail("files are not in the order of their start") }
        checkNumbers()
    }

    private mutating func listedFile(_ entry: JSONValue) -> ListedFile? {
        let name = entry["name"]?.string ?? "?"
        guard let start = entry["start"]?.number, start >= 0 else {
            fail("\(name): start is \(entry["start"] ?? .null), expected seconds")
            return nil
        }
        guard let timecode = entry["timecode"]?.string else {
            fail("\(name): timecode is \(entry["timecode"] ?? .null)")
            return nil
        }
        guard let source = source(of: entry, name: name) else { return nil }
        let end = entry["end"]?.number
        let state = entry["state"]?.string ?? "?"
        switch expectation.ending {
        case .finalized:
            if state != "finalized" { fail("\(name): state is \(state), expected finalized") }
            if end == nil || end! < start { fail("\(name): end is \(entry["end"] ?? .null), expected seconds after its start") }
        case .killed:
            if state != "recording" { fail("\(name): state after a kill is \(state), expected recording") }
            if entry["end"] != .null { fail("\(name): end after a kill is \(entry["end"] ?? .null), expected null") }
        }
        guard let (stamp, rest) = TimeOfDay.fileNameStamp(name) else {
            fail("\(name): the name does not start with its date and time")
            return nil
        }
        let label = String(rest.dropLast(".mov".count)).replacing(#/ \(\d+\)$/#, with: "")
        if let started, abs(TimeOfDay.difference(stamp, (started + start).rounded(.down))) > 1 {
            fail("\(name): the name's time is not the file's start, \(start) s after the recording's start")
        }
        if let started {
            let expected = TimecodeValue.possible(recordingStarted: started, fileStart: start)
            if !expected.contains(where: { TimecodeValue(timecode) == $0 }) {
                let wanted = expected.map(\.description).joined(separator: " or ")
                fail("\(name): timecode is \(timecode), expected \(wanted) from started and start")
            }
        }
        return ListedFile(name: name, source: source, label: label, start: start, end: end, timecode: timecode, state: state,
                          calibration: entry["calibration"]?.string, delay: (entry["pictureDelay"] ?? entry["audioInputDelay"] ?? entry["systemAudioDelay"])?.number)
    }

    private mutating func source(of entry: JSONValue, name: String) -> ListedFile.Source? {
        let keys = entry.keys ?? []
        if entry["camera"] != nil {
            if keys != Self.cameraFileKeys { fail("\(name): the keys are \(keys.sorted()), expected \(Self.cameraFileKeys.sorted())") }
            guard let uniqueID = entry["cameraUniqueID"]?.string, let camera = entry["camera"]?.string,
                  let size = entry["frameSize"]?.array?.compactMap(\.integer), size.count == 2, size.allSatisfy({ $0 > 0 && $0 % 2 == 0 }),
                  let guides = entry["guideTracks"]?.array?.compactMap(\.string),
                  let repeated = entry["framesRepeatedForLateness"]?.integer, repeated >= 0
            else {
                fail("\(name): a camera file entry without cameraUniqueID, camera, an even frameSize, guideTracks or framesRepeatedForLateness")
                return nil
            }
            if guides != expectation.settings.guideTracks {
                fail("\(name): guideTracks are \(guides), expected \(expectation.settings.guideTracks)")
            }
            return .camera(uniqueID: uniqueID, name: camera, frameSize: size, guideTracks: guides)
        }
        if entry["audioSource"] == nil {
            if keys != Self.screenFileKeys { fail("\(name): the keys are \(keys.sorted()), expected \(Self.screenFileKeys.sorted())") }
            guard let uuid = entry["screenUUID"]?.string, let screen = entry["screen"]?.string,
                  let size = entry["frameSize"]?.array?.compactMap(\.integer), size.count == 2,
                  size.allSatisfy({ $0 > 0 && $0 % 2 == 0 }),
                  let guides = entry["guideTracks"]?.array?.compactMap(\.string),
                  let repeated = entry["framesRepeatedForLateness"]?.integer, repeated >= 0
            else {
                fail("\(name): a screen file entry without screenUUID, screen, an even frameSize, guideTracks or framesRepeatedForLateness")
                return nil
            }
            if guides != expectation.settings.guideTracks {
                fail("\(name): guideTracks are \(guides), expected \(expectation.settings.guideTracks)")
            }
            return .screen(uuid: uuid, name: screen, frameSize: size, guideTracks: guides)
        }
        let finalized = expectation.ending == .finalized
        if finalized ? entry["clockDriftCorrection"]?.number == nil : entry["clockDriftCorrection"] != .null {
            fail("\(name): clockDriftCorrection is \(entry["clockDriftCorrection"] ?? .null)")
        }
        if let ppm = entry["clockDriftPpm"], ppm != .null && (!finalized || ppm.number == nil) {
            fail("\(name): clockDriftPpm is \(ppm)")
        }
        if entry["audioSource"] == .string(Self.systemAudioSource) {
            if keys != Self.systemAudioFileKeys { fail("\(name): the keys are \(keys.sorted()), expected \(Self.systemAudioFileKeys.sorted())") }
            if entry["channels"] != .string("stereo") { fail("\(name): channels is \(entry["channels"] ?? .null), expected stereo") }
            return .systemAudio
        }
        if keys != Self.audioInputFileKeys { fail("\(name): the keys are \(keys.sorted()), expected \(Self.audioInputFileKeys.sorted())") }
        guard let uid = entry["audioSourceUID"]?.string, let source = entry["audioSource"]?.string,
              let channels = entry["channels"]?.integer, channels > 0
        else {
            fail("\(name): an audio file entry without audioSourceUID, audioSource or a channel count")
            return nil
        }
        return .audioInput(uid: uid, name: source, channels: channels)
    }

    /// Every label is `<kind> <n> - <name>`; a source keeps its number,
    /// two sources never share one, and the system audio is always 0.
    private mutating func checkNumbers() {
        var screenNumbers: [String: Int] = [:]
        var cameraNumbers: [String: Int] = [:]
        var audioNumbers: [String: Int] = [:]
        for file in files {
            switch file.source {
            case .systemAudio:
                if file.label != Self.systemAudioLabel { fail("\(file.name): the label is not \(Self.systemAudioLabel)") }
            case .screen(let uuid, let name, _, _):
                guard let number = number(in: file, kind: "Screen", name: name) else { continue }
                if screenNumbers[uuid, default: number] != number { fail("\(file.name): screen \(uuid) changed its number") }
                screenNumbers[uuid] = number
            case .camera(let uniqueID, let name, _, _):
                guard let number = number(in: file, kind: "Camera", name: name) else { continue }
                if cameraNumbers[uniqueID, default: number] != number { fail("\(file.name): camera \(uniqueID) changed its number") }
                cameraNumbers[uniqueID] = number
            case .audioInput(let uid, let name, _):
                guard let number = number(in: file, kind: "Audio", name: name) else { continue }
                if audioNumbers[uid, default: number] != number { fail("\(file.name): audio input \(uid) changed its number") }
                audioNumbers[uid] = number
            }
        }
        if Set(screenNumbers.values).count != screenNumbers.count { fail("two screens share a number: \(screenNumbers)") }
        if Set(cameraNumbers.values).count != cameraNumbers.count { fail("two cameras share a number: \(cameraNumbers)") }
        if Set(audioNumbers.values).count != audioNumbers.count { fail("two audio inputs share a number: \(audioNumbers)") }
    }

    private mutating func number(in file: ListedFile, kind: String, name: String) -> Int? {
        let namePart = name.replacing(/[\/:]/, with: "-")
        guard let match = file.label.wholeMatch(of: /(\w+) (\d+) - (.*)/), match.1 == kind, String(match.3) == namePart,
              let number = Int(match.2), number > 0
        else {
            fail("\(file.name): the label is not \"\(kind) <n> - \(namePart)\"")
            return nil
        }
        return number
    }

    // MARK: Virtual screens and played audio inputs

    private mutating func checkVirtualScreens(_ events: JSONValue?) {
        let virtualUUIDs = Set(expectation.virtualScreenFiles.map(\.screenUUID))
        let actual = files.filter { if case .screen(let uuid, _, _, _) = $0.source { virtualUUIDs.contains(uuid) } else { false } }
        let expected = expectation.virtualScreenFiles
        if actual.count != expected.count {
            fail("the virtual screens have \(actual.count) screen files, expected \(expected.count): \(actual.map(\.name))")
        }
        let virtualEvents = (events?.array ?? []).filter {
            $0["screen"]?.string.map(expectation.isVirtualScreenName) == true
        }
        let kinds = virtualEvents.map { $0["event"]?.string ?? "?" }
        let expectedKinds = expectation.virtualScreenEvents.map(\.event)
        if kinds == expectedKinds {
            let noticeIndices = Set(expected.compactMap(\.noticedBy))
            for (index, (event, wanted)) in zip(virtualEvents, expectation.virtualScreenEvents).enumerated()
            where noticeIndices.contains(index) {
                guard let at = event["at"]?.number else { continue }
                eventTimes[index] = at
                if outside(at, wanted.expected) == nil { notices[index] = at }
            }
        }
        var numbers: [Int] = []
        for (index, (file, wanted)) in zip(actual, expected).enumerated() {
            guard case .screen(let uuid, let name, let size, _) = file.source else { continue }
            if uuid != wanted.screenUUID { fail("\(file.name): screen \(uuid), expected \(wanted.screenUUID)") }
            if !expectation.isVirtualScreenName(name) {
                fail("\(file.name): screen \(name), expected a name starting one of \(expectation.virtualScreenNames)")
            }
            if size != wanted.frameSize { fail("\(file.name): frameSize \(size), expected \(wanted.frameSize)") }
            var startedBy = wanted.startedBy
            defer { if let anchor = startedBy.anchor { startUps[index] = file.start - (anchor.time + expectation.settleTime) } }
            if let noticeIndex = wanted.noticedBy {
                let name = expectation.virtualScreenEvents[noticeIndex].event
                startedBy.notice = notices[noticeIndex]
                if startedBy.notice == nil {
                    let reason = eventTimes[noticeIndex].map { String(format: "%@ at %.2f s, is outside its window", name, $0) } ?? "\(name), is missing"
                    fail("\(file.name): its start is not checked: the recorder's notice, \(reason)")
                }
            }
            if wanted.noticedBy == nil || startedBy.notice != nil,
               let wrong = outside(file.start, ExpectedTime(change: startedBy, kind: .started)) {
                fail("\(file.name): starts at \(wrong)")
            }
            if expectation.ending == .finalized, let fileEnd = file.end {
                if let endedBy = wanted.endedBy {
                    if let wrong = outside(fileEnd, endedBy) { fail("\(file.name): ends at \(wrong)") }
                } else if abs(fileEnd - expectation.stoppedAt) > expectation.timeTolerance {
                    fail("\(file.name): ends at \(fileEnd), expected \(expectation.stoppedAt)")
                }
            }
            if let match = file.label.wholeMatch(of: /Screen (\d+) - .*/), let number = Int(match.1) { numbers.append(number) }
        }
        if let first = numbers.first {
            if first != expectation.ownScreenCount + 1 {
                fail("the first virtual screen is screen \(first), expected \(expectation.ownScreenCount + 1), after the Mac's own")
            }
        }
        guard kinds == expectedKinds else {
            fail("the virtual screens' events are \(kinds), expected \(expectedKinds)")
            return
        }
        for (event, wanted) in zip(virtualEvents, expectation.virtualScreenEvents) {
            guard let at = event["at"]?.number else {
                fail("event \(event) has no time")
                continue
            }
            if let wrong = outside(at, wanted.expected) { fail("\(wanted.event) at \(wrong)") }
        }
    }

    /// The failure's text when `time` is outside the change's window, else nil.
    private func outside(_ time: Double, _ expected: ExpectedTime) -> String? {
        let window = expected.change.window(expected.kind, settleTime: expectation.settleTime, tolerance: expectation.timeTolerance,
                                            firstFrameLimit: expectation.firstFrameLimit)
        guard !window.contains(time) else { return nil }
        let follows = switch (expected.kind, expected.change.anchor) {
        case (.settled, let anchor?), (.started, let anchor?): String(format: "the settle time after %@ at %.2f s", anchor.source.description, anchor.time)
        default: expected.kind.description
        }
        return String(format: "%.2f s, expected %.2f s to %.2f s, ", time, window.lowerBound, window.upperBound) + follows
    }

    private mutating func checkPlayedAudioInputs(_ events: JSONValue?) {
        for input in expectation.playedAudioInputs {
            let listed = files.filter { if case .audioInput(let uid, _, _) = $0.source { uid == input.uid } else { false } }
            guard listed.count == 1, case .audioInput(_, let name, let channels) = listed[0].source else {
                fail("\(input.name) has \(listed.count) audio files, expected 1")
                continue
            }
            if name != input.name { fail("\(listed[0].name): audioSource \(name), expected \(input.name)") }
            if channels != input.channels { fail("\(listed[0].name): channels \(channels), expected \(input.channels)") }
            let inputEvents = (events?.array ?? []).filter { $0["audioSource"] == .string(input.name) }
            if !inputEvents.isEmpty { fail("\(input.name) has events, expected none: \(inputEvents)") }
        }
        let systemAudioFiles = files.filter { $0.source == .systemAudio }
        let expectedCount = expectation.settings.systemAudio ? 1 : 0
        if systemAudioFiles.count != expectedCount {
            fail("the system audio has \(systemAudioFiles.count) audio files, expected \(expectedCount)")
        }
    }

    // MARK: Cameras

    /// Each expected camera's files, in order, their frame sizes and times, its events in order at their times, and
    /// its calibration; no file of any other camera.
    private mutating func checkCameras(_ events: JSONValue?) {
        var byCamera: [String: [ListedFile]] = [:]
        for file in files { if case .camera(let uniqueID, _, _, _) = file.source { byCamera[uniqueID, default: []].append(file) } }
        let expectedIDs = Set(expectation.cameras.map(\.uniqueID))
        for (uniqueID, listed) in byCamera.sorted(by: { $0.key < $1.key }) where !expectedIDs.contains(uniqueID) {
            fail("camera \(listed[0].sourceName) (\(uniqueID)) has \(listed.count) files, expected none: \(listed.map(\.name))")
        }
        for camera in expectation.cameras {
            let listed = byCamera[camera.uniqueID] ?? []
            if listed.count != camera.files.count {
                fail("camera \(camera.name) has \(listed.count) files, expected \(camera.files.count): \(listed.map(\.name))")
            }
            for (file, wanted) in zip(listed, camera.files) {
                guard case .camera(_, let name, let size, _) = file.source else { continue }
                if name != camera.name { fail("\(file.name): camera \(name), expected \(camera.name)") }
                if size != wanted.frameSize { fail("\(file.name): frameSize \(size), expected \(wanted.frameSize)") }
                if !wanted.starts.contains(file.start) { fail("\(file.name): starts at \(Self.range(file.start, wanted.starts))") }
                if expectation.ending == .finalized, let end = file.end {
                    if let ends = wanted.ends {
                        if !ends.contains(end) { fail("\(file.name): ends at \(Self.range(end, ends))") }
                    } else if !expectation.endsAtTheStop(end) {
                        fail("\(file.name): ends at \(Self.seconds(end)) s, expected \(expectation.stopBounds), the stop")
                    }
                }
                let calibration = camera.pictureDelay == nil ? "basic" : "full"
                if file.calibration != calibration || file.delay != camera.pictureDelay {
                    fail("\(file.name): calibration \(file.calibration ?? "-") with the picture delay \(file.delay.map { "\($0)" } ?? "null"), expected \(calibration) with \(camera.pictureDelay.map { "\($0)" } ?? "null")")
                }
            }
            let cameraEvents = (events?.array ?? []).filter { $0["camera"]?.string == camera.name && $0["event"]?.string != "default camera changed" }
            let kinds = cameraEvents.map { $0["event"]?.string ?? "?" }
            guard kinds == camera.events.map(\.event) else {
                fail("camera \(camera.name)'s events are \(kinds) at \(cameraEvents.map { $0["at"]?.number ?? -1 }), expected \(camera.events.map(\.event))")
                continue
            }
            for (event, wanted) in zip(cameraEvents, camera.events) {
                guard let at = event["at"]?.number else {
                    fail("event \(event) has no time")
                    continue
                }
                if !wanted.at.contains(at) { fail("\(wanted.event) of \(camera.name) at \(Self.range(at, wanted.at))") }
            }
        }
    }

    private static func range(_ time: Double, _ window: ClosedRange<Double>) -> String {
        String(format: "%.2f s, expected %.2f s to %.2f s", time, window.lowerBound, window.upperBound)
    }

    // MARK: From the start to the stop

    /// A file of a source no event names runs the whole recording: it starts
    /// by the latest common start (D94) and, when finalized, ends at the
    /// stop. The played audio inputs are such sources.
    private mutating func checkSpan(_ events: JSONValue?) {
        // The system audio has no gaps in a played recording; one fails, and does not exempt its file from the span.
        let gapsOfTheSystemAudio = (events?.array ?? []).filter {
            $0["event"]?.string == "audio input gap" && $0["audioSource"]?.string == Self.systemAudioSource
        }
        if !gapsOfTheSystemAudio.isEmpty { fail("the system audio has an audio input gap, expected none: \(gapsOfTheSystemAudio.map(Self.gapText).joined(separator: "; "))") }
        let named = Set((events?.array ?? []).filter { !gapsOfTheSystemAudio.contains($0) }
            .flatMap { [$0["screen"]?.string, $0["camera"]?.string, $0["audioSource"]?.string].compactMap(\.self) })
        let latestStart = expectation.latestCommonStart + expectation.timeTolerance
        // An audio input's file starts with its sound (D69), so only screens and the system audio start at the common start.
        let starts = files.filter { !named.contains($0.sourceName) && !$0.source.isAudioInput }.map(\.start)
        if let first = starts.min(), let last = starts.max(), last - first > 0.001 {
            fail("the files of sources no event names start at \(String(format: "%.3f", first)) s to \(String(format: "%.3f", last)) s, expected together at the common start")
        }
        if expectation.ending == .finalized { checkVideoEnds(of: files.filter { !named.contains($0.sourceName) }) }
        for file in files where !named.contains(file.sourceName) {
            if file.start > latestStart {
                fail("\(file.name): starts at \(Self.seconds(file.start)) s, expected by \(Self.seconds(latestStart)) s, the latest common start and the tolerance")
            }
            if expectation.ending == .finalized, let end = file.end, !expectation.endsAtTheStop(end) {
                fail("\(file.name): ends at \(Self.seconds(end)) s, expected \(expectation.stopBounds), the stop")
            }
        }
    }

    /// The video files that run the whole recording end together, each at most a frame after the audio's end: both
    /// end at the stop moment, the video at the first tick boundary at or after it. A file that starts at or after the
    /// stop moment (one frame, recorder.md) cannot be one of them: a file of a source no event names starts by the common start.
    private mutating func checkVideoEnds(of wholeRecording: [ListedFile]) {
        let videoEnds = wholeRecording.filter { !$0.source.isAudio }.compactMap { file in file.end.map { (file, $0) } }
        if let first = videoEnds.map(\.1).min(), let last = videoEnds.map(\.1).max(), last - first > Self.endTolerance {
            fail("the video files of sources no event names end at \(Self.secondsText(first)) s to \(Self.secondsText(last)) s, expected together")
        }
        guard let audioEnd = wholeRecording.filter(\.source.isAudio).compactMap(\.end).max() else { return }
        for (file, end) in videoEnds where end > audioEnd + Self.frameSeconds + Self.endTolerance {
            fail("\(file.name): the video ends at \(Self.secondsText(end)) s, more than a frame after the audio's end at \(Self.secondsText(audioEnd)) s")
        }
    }

    /// One frame of the recording's tick grid (recorder.md), restated here, not read from the recorder's code.
    private static let frameSeconds = 1.0 / 30
    /// The manifest gives its times to the millisecond.
    private static let endTolerance = 0.001

    private static func secondsText(_ value: Double) -> String { String(format: "%.3f", value) }

    /// What a gap event gives; a time or length it lacks is unknown, never 0.
    private static func gapText(_ gap: JSONValue) -> String {
        let at = gap["at"]?.number.map { "at \($0) s" } ?? "at an unknown time"
        let length = gap["length"]?.number.map { "\($0) s" } ?? "unknown"
        return "\(at), length \(length)"
    }

    /// Seconds to a tenth, for failure lines.
    static func seconds(_ value: Double) -> String { String(format: "%.1f", value) }

    /// No event ends a file by a failure, other than those a scenario provokes in a camera on purpose.
    private mutating func checkFailureEvents(_ events: JSONValue?) {
        for event in events?.array ?? [] {
            let provoked = expectation.cameras.first { $0.name == event["camera"]?.string }?.events.map(\.event) ?? []
            if let kind = event["event"]?.string, Self.failureEvents.contains(kind), !provoked.contains(kind) {
                fail("a failure event: \(event)")
            }
        }
    }
}
