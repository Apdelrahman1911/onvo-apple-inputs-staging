/// How much a page may ask for. All times are in milliseconds.
struct PageLimits {
    /// Counts per second. The count starts over once a second has passed.
    struct Window {
        let limit: Int
        private var start = -Double.infinity
        private var count = 0

        init(limit: Int) { self.limit = limit }

        mutating func take(_ now: Double) -> Bool {
            if now - start >= 1000 {
                start = now
                count = 0
            }
            count += 1
            return count <= limit
        }
    }

    private var commands = Window(limit: 48)
    private var storage = Window(limit: 12)
    private var openStorage = 0
    private var motion = 4.0
    private var lastMotion = 0.0
    private var lastPositions = -Double.infinity

    mutating func takeCommand(_ now: Double) -> Bool { commands.take(now) }

    /// At most four at a time. Every `true` needs one `endStorage()`.
    mutating func beginStorage(_ now: Double) -> Bool {
        guard storage.take(now), openStorage < 4 else { return false }
        openStorage += 1
        return true
    }

    mutating func endStorage() { openStorage -= 1 }

    /// Spreads the burst of a renderer over the second, so that movement is not lost once the
    /// first frames of a second used it up.
    mutating func takeMotion(_ now: Double) -> Bool {
        motion = min(4, motion + (now - lastMotion) * 0.03)
        lastMotion = now
        guard motion >= 1 else { return false }
        motion -= 1
        return true
    }

    mutating func takePositions(_ now: Double) -> Bool {
        guard now - lastPositions >= 80 else { return false }
        lastPositions = now
        return true
    }
}
