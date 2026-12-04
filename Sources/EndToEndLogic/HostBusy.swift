/// Whether the host is too busy for the VM's timing to be judged: its load before a VM starts, the VM's audio
/// before a calibration scenario. A scenario not run for it is neither a pass nor a fail (`RunTally.notRun`).
public enum HostBusy {
    public static func load(_ oneMinute: Double) -> Bool { oneMinute > EndToEndValues.hostLoadLimit }
    public static func audio(slips: Int) -> Bool { slips > EndToEndValues.probeSlipLimit }
}
