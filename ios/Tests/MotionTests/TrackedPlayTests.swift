import Foundation
import Testing

@testable import Motion

struct TrackedPlayTests {
    @Test func onlyActiveFramesCountOncePerSession() {
        var play = TrackedPlay()
        func input(_ time: TimeInterval) -> Bool { play.input(at: time) }
        for i in 0...400 { #expect(!input(Double(i) / 8)) }
        play.handle(.gameStart)
        for i in 0...120 { #expect(!input(Double(i) / 8)) }
        play.interrupt()
        #expect(!input(15.125))
        #expect(!input(900))
        for i in 1...119 { #expect(!input(900 + Double(i) / 8)) }
        #expect(input(915))
        play.handle(.gameStart)
        for i in 0...400 { #expect(!input(915 + Double(i) / 8)) }
    }

    @Test func webLifecycleRequiresANewStartAfterAbortOrReplay() {
        var play = TrackedPlay()
        func thirtySeconds() -> Int {
            (0...240).filter { play.input(at: Double($0) / 8) }.count
        }
        for end in [GameEvent.restart, .gameOver(resultJSON: nil), .ready] {
            play.handle(.gameStart)
            play.handle(end)
            #expect(thirtySeconds() == 0)
            play.handle(.gameStart)
            #expect(thirtySeconds() == 1)
            play.handle(.score(12))
            play.handle(.gameStart)
            #expect(thirtySeconds() == 0)
        }
    }

    @Test func privateDailyCountsExpireAtIndiaMidnight() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("TrackedPlay/days.json")
        func record(_ day: Int, offset: Double = 0) throws {
            let date = Date(timeIntervalSince1970: Double(day * 86400 - 19800) + offset)
            try PlayDays.append(in: dir, date: date)
        }
        try record(20000, offset: -1)
        try record(20000)
        try record(20000, offset: 300)
        try record(20030)
        let data = try Data(contentsOf: file)
        let totals = try JSONDecoder().decode(PlayDays.self, from: data)
        #expect(totals.counts == ["20000": 2, "20030": 1])
        let fields = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(fields.keys) == ["version", "counts"])
        #expect(throws: CocoaError.self) { try record(20000) }
        #expect(try Data(contentsOf: file) == data)

        let saturated = Data(#"{"version":1,"counts":{"20030":2881}}"#.utf8)
        try saturated.write(to: file)
        try record(20030)
        #expect(try Data(contentsOf: file) == saturated)
        try record(20031)
        let next = try JSONDecoder().decode(PlayDays.self, from: Data(contentsOf: file))
        #expect(next.counts == ["20030": 2881, "20031": 1])
    }
}
