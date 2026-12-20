/// Prints one line per scenario, and remembers whether any failed.
struct Report {
    private(set) var failures = 0

    /// Records a scenario's result: PASS with `summary`, or FAIL with every
    /// problem on its own line below.
    mutating func record(_ name: String, summary: String, problems: [String]) {
        if problems.isEmpty {
            print("PASS  \(name): \(summary)")
        } else {
            failures += 1
            print("FAIL  \(name)")
            for problem in problems { print("        \(problem)") }
        }
    }

    /// Records a scenario that couldn't run, with the reason.
    mutating func recordError(_ name: String, _ reason: String) {
        failures += 1
        print("FAIL  \(name): \(reason)")
    }
}
