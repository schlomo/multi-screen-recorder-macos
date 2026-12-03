/// Which of the recorder's lines a calibration run tells (D94): its problems, as `problem` says it, unless a failure
/// event line tells the same failure (`ofAnEvent`), and the failure event lines; the other event lines are not told.
public enum CalibrationLines {
    public static func told(eventLine: String, isFailure: Bool) -> String? {
        isFailure ? eventLine : nil
    }

    public static func told(problem: RecordingProblem, ofAnEvent: Bool) -> String? {
        ofAnEvent ? nil : problem.problem
    }
}
