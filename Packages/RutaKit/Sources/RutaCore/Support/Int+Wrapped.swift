extension Int {
    /// This value wrapped into `0..<count`, so that it counts backward from
    /// the end when negative: 3 wrapped into 3 is 0, and -1 is 2.
    ///
    /// Repeat presses of a snap or tile hotkey cycle through a few variants.
    /// Callers just add or subtract 1 and let this find the variant, without
    /// caring where the cycle ends. Swift's `%` keeps the sign of the left side
    /// (-1 % 3 is -1), so a negative remainder moves up by one `count`. Unlike
    /// `(value % count + count) % count`, this can't overflow.
    ///
    /// - Precondition: `count` is at least 1.
    func wrapped(into count: Int) -> Int {
        precondition(count > 0, "Can't wrap into an empty range")
        let remainder = self % count
        return remainder < 0 ? remainder + count : remainder
    }
}
