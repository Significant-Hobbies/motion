// Motion Maker is open-ended, so gameOver is not a measure of active play.
// A session qualifies once, after 30 cumulative seconds of tracked game input.
// Neither the timer nor the on-device aggregate accepts pose data.
import Foundation

struct TrackedPlay {
    private var active = false
    private var previous: TimeInterval?
    private var elapsed: TimeInterval = 0

    mutating func start() {
        guard !active else { return }
        self = TrackedPlay()
        active = true
    }

    mutating func interrupt() {
        previous = nil
    }

    mutating func input(at time: TimeInterval) -> Bool {
        guard active, time.isFinite, elapsed < 30 else { return false }
        defer { previous = time }
        guard let previous else { return false }
        let delta = time - previous
        // Dropped tracking, app suspension and long frame gaps earn no time.
        guard delta > 0, delta <= 0.25 else { return false }
        elapsed += delta
        return elapsed >= 30
    }
}

// Private app container only. Retain today and 30 completed India dates.
// Day numbers count from the Unix epoch, with midnight at UTC+05:30.
struct PlayDays: Codable {
    private(set) var version = 1
    private(set) var counts: [String: Int] = [:]

    static func record() {
        #if os(iOS) && !targetEnvironment(simulator) && !DEBUG
            guard GameConfig.source == .bundled else { return }
            let date = Date()
            queue.async {
                do {
                    let directory = try FileManager.default.url(
                        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                    try append(in: directory, date: date)
                } catch {
                    // A missing measurement must never interrupt the game.
                }
            }
        #endif
    }

    private static let queue = DispatchQueue(label: "motion.tracked-play", qos: .utility)

    static func append(in directory: URL, date: Date) throws {
        var folder = directory.appendingPathComponent("TrackedPlay", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try folder.setResourceValues(flags)
        let file = folder.appendingPathComponent("days.json")
        var days = PlayDays()
        if FileManager.default.fileExists(atPath: file.path) {
            days = try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
        }
        let today = Int((date.timeIntervalSince1970 + 19800) / 86400)
        guard days.version == 1, days.counts.count <= 31,
            days.counts.allSatisfy({ key, value in
                guard let day = Int(key) else { return false }
                return key == String(day) && day <= today && (1...2881).contains(value)
            })
        else { throw CocoaError(.fileReadCorruptFile) }
        days.counts = days.counts.filter { (Int($0.key) ?? 0) >= today - 30 }
        days.counts[String(today), default: 0] += 1
        try JSONEncoder().encode(days).write(to: file, options: [.atomic, .completeFileProtection])
    }
}
