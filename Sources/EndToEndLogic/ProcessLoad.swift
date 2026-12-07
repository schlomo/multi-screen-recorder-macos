import Foundation

/// What took the VM's CPU during a calibration run, from snapshots of `ps`: for the run log, so a slow stretch shows
/// which process was busy.
public enum ProcessLoad {
    public typealias Snapshot = [Int: (seconds: Double, name: String)]

    /// `ps`'s arguments for a snapshot.
    public static let psArguments = ["-A", "-o", "pid=,cputime=,comm="]

    /// Each process's CPU time and name (its path's last part) from `ps -A -o pid=,cputime=,comm=`.
    public static func parse(_ text: String) -> Snapshot {
        var read: Snapshot = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, let pid = Int(parts[0]), let seconds = seconds(String(parts[1])) else { continue }
            read[pid] = (seconds, URL(filePath: String(parts[2])).lastPathComponent)
        }
        return read
    }

    /// `ps`'s CPU time: minutes and seconds, or hours, minutes and seconds.
    static func seconds(_ time: String) -> Double? {
        let fields = time.split(separator: ":").map { Double($0) }
        guard (2...3).contains(fields.count), fields.allSatisfy({ $0 != nil }) else { return nil }
        return fields.reduce(0) { $0 * 60 + $1! }
    }

    /// The `top` busiest processes, each by its CPU time between the first and last snapshot it was seen in, as a share
    /// of `wall` seconds, after all processes' total.
    public static func busiest(first: Snapshot, last: Snapshot, wall: Double, top: Int) -> String {
        let used = last.compactMap { pid, end in first[pid].map { (name: end.name, seconds: end.seconds - $0.seconds) } }
            .filter { $0.seconds > 0 }.sorted { $0.seconds > $1.seconds }
        let share = { (seconds: Double) in String(format: "%.0f %%", seconds / wall * 100) }
        return String(format: "CPU over %.1f s: all ", wall) + share(used.map(\.seconds).reduce(0, +))
            + used.prefix(top).map { ", \($0.name) \(share($0.seconds))" }.joined()
    }
}
