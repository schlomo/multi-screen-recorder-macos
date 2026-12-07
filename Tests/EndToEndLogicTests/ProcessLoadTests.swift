import Testing
@testable import EndToEndLogic

struct ProcessLoadTests {
    /// `ps -A -o pid=,cputime=,comm=` lines: each process's CPU time, minutes and seconds or hours too, its name the rest.
    @Test func eachProcessesCPUTimeIsReadFromPs() {
        let read = ProcessLoad.parse("""
              1   0:01.50 /sbin/launchd
            412   1:02:03.25 /System/Library/Frameworks/Screen Capture.framework/replayd
            bad line
            """)
        #expect(read[1]?.seconds == 1.5 && read[1]?.name == "launchd")
        #expect(read[412]?.seconds == 3723.25 && read[412]?.name == "replayd")
        #expect(read.count == 2)
    }

    /// The busiest processes over a run: CPU time between the first and last snapshot each was seen in, as a share of
    /// the run's wall time, with all processes' total; a process seen once took nothing measurable.
    @Test func theBusiestProcessesAreTheirCPUTimeOverTheRun() {
        let first = [1: (seconds: 1.0, name: "replayd"), 2: (seconds: 5.0, name: "msr"), 3: (seconds: 0.0, name: "idle")]
        let last = [1: (seconds: 7.0, name: "replayd"), 2: (seconds: 9.0, name: "msr"), 3: (seconds: 0.0, name: "idle"),
                    4: (seconds: 3.0, name: "late")]
        #expect(ProcessLoad.busiest(first: first, last: last, wall: 20, top: 2) == "CPU over 20.0 s: all 50 %, replayd 30 %, msr 20 %")
    }

    @Test func overloadsAreCountedInTheLog() {
        #expect(SystemLog.overloads(in: "a HALS_IOContext Audio IO Overload x\nother\nAudio IO Overload\n") == 2)
    }
}
