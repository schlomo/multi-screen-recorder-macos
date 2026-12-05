import Testing
@testable import EndToEndLogic

@Suite struct RunTallyTests {
    @Test func everyScenarioPassedAndRestoredIsAPass() {
        var tally = RunTally(total: 2)
        tally.passed()
        tally.passed()
        #expect(tally.verdict(finalRestoreSucceeded: true) == .passed("msr-end-to-end: all 2 scenarios passed"))
    }

    @Test func aRestoreThatFailedMidRunIsNeverAPass() {
        var tally = RunTally(total: 6)
        tally.passed()
        tally.passed()
        tally.stopped("the restore after tone failed")
        #expect(tally.verdict(finalRestoreSucceeded: true) == .failed([
            "msr-end-to-end: stopped, the restore after tone failed; 2 of 6 scenarios ran",
        ]))
    }

    /// A scenario not run because the host was busy is neither a pass nor a fail: the run says so and is not a pass.
    @Test func aScenarioNotRunForABusyHostIsNeitherPassNorFail() {
        var tally = RunTally(total: 2)
        tally.passed()
        tally.notRun()
        #expect(tally.verdict(finalRestoreSucceeded: true) == .notRun(["msr-end-to-end: 1 of 2 scenarios not run: host busy"]))
        var mixed = RunTally(total: 2)
        mixed.notRun()
        mixed.failed()
        #expect(mixed.verdict(finalRestoreSucceeded: true) == .failed([
            "msr-end-to-end: 1 of 2 scenarios failed", "msr-end-to-end: 1 of 2 scenarios not run: host busy",
        ]))
    }

    /// The host is busy above the 1-minute load limit; the VM's audio is when a short probe's relay slips too often.
    @Test func busyIsALoadOrAProbeAboveItsLimit() {
        #expect(!HostBusy.load(EndToEndValues.hostLoadLimit))
        #expect(HostBusy.load(EndToEndValues.hostLoadLimit + 0.01))
        #expect(!HostBusy.audio(slips: EndToEndValues.probeSlipLimit))
        #expect(HostBusy.audio(slips: EndToEndValues.probeSlipLimit + 1))
    }

    @Test func fewerScenariosThanAskedForAreNeverAPass() {
        var tally = RunTally(total: 3)
        tally.passed()
        #expect(tally.verdict(finalRestoreSucceeded: true) == .failed(["msr-end-to-end: only 1 of 3 scenarios ran"]))
    }

    @Test func aFailedStepBeforeTheScenariosFailsTheRun() {
        var tally = RunTally(total: 1)
        tally.stepFailed("the start window: no window of process 7 on screen within 20 s")
        tally.passed()
        #expect(tally.verdict(finalRestoreSucceeded: true) == .failed([
            "msr-end-to-end: the start window: no window of process 7 on screen within 20 s",
        ]))
    }

    @Test func aFailedScenarioOrAFailedFinalRestoreFails() {
        var tally = RunTally(total: 2)
        tally.passed()
        tally.failed()
        #expect(tally.verdict(finalRestoreSucceeded: true) == .failed(["msr-end-to-end: 1 of 2 scenarios failed"]))
        var restoredBadly = RunTally(total: 1)
        restoredBadly.passed()
        #expect(restoredBadly.verdict(finalRestoreSucceeded: false) == .failed([
            "msr-end-to-end: the final restore failed; run msr-end-to-end restore with the run's --scratch-folder",
        ]))
    }
}
