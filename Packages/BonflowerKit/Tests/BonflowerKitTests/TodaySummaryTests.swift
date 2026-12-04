import XCTest
@testable import BonflowerKit

final class TodaySummaryTests: XCTestCase {
    func fixture() throws -> BoardResponse {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "board", withExtension: "json", subdirectory: "Fixtures"))
        return try JSONDecoder().decode(BoardResponse.self, from: Data(contentsOf: url))
    }

    func testSummaryFromBoard() throws {
        let s = try XCTUnwrap(TodaySummary(board: fixture()))
        XCTAssertEqual(s.challengeName, "December Challenge")
        XCTAssertEqual(s.phase, .active)
        XCTAssertEqual(s.dayNumber, 4)
        XCTAssertEqual(s.totalDays, 31)
        XCTAssertEqual(s.livesTotal, 3)
        XCTAssertEqual(s.livesLeft, 2)
        XCTAssertEqual(s.myHue, 30)
        // Archived and not-yet-created rows are left out; the rest are in board order.
        XCTAssertEqual(s.rows.map(\.id), ["c1", "c2"])
        XCTAssertEqual(s.rows.map(\.mark), [.done, .open])
        XCTAssertEqual(s.loggedCount, 1)
        // Friends: out players are left out; a day-closing autoFail isn't a check-in; a skip is.
        XCTAssertEqual(s.friends.map(\.name), ["Sam", "Ari"])
        XCTAssertEqual(s.friends.map(\.loggedToday), [true, false])
        XCTAssertEqual(s.friends.map(\.hue), [150, nil])
    }

    func testRolloverClearsMarks() throws {
        let s = try XCTUnwrap(TodaySummary(board: fixture()))
        let t = s.rolledOver(to: "2026-12-05")
        XCTAssertEqual(t.today, "2026-12-05")
        XCTAssertEqual(t.dayNumber, 5)
        XCTAssertTrue(t.rows.allSatisfy { $0.mark == .open })
        XCTAssertTrue(t.friends.allSatisfy { !$0.loggedToday })
        XCTAssertEqual(s.rolledOver(to: "2026-12-04"), s, "same day: unchanged")
        XCTAssertEqual(s.rolledOver(to: "2027-01-01").phase, .ended)
    }

    func testLobby() {
        var s = TodaySummary.sample
        s.phase = .lobby
        s.today = "2026-11-28"
        XCTAssertNil(s.dayNumber)
        XCTAssertEqual(s.daysUntilStart, 3)
        XCTAssertEqual(s.rolledOver(to: "2026-12-01").phase, .active)
    }

    func testCachedRoundTrip() throws {
        let s = try XCTUnwrap(TodaySummary(board: fixture()))
        let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970
        let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970
        let back = try d.decode(TodaySummary.self, from: e.encode(s))
        XCTAssertEqual(back.rows, s.rows)
        XCTAssertEqual(back.today, s.today)
    }
}

final class CredentialsTests: XCTestCase {
    func testFromLocalStorage() {
        let c = Credentials(rawTokens: #"{"abcdefgh2345":"abcdefgh2345.secret","zzzzzzzzzzzz":""}"#, rawCurrent: "abcdefgh2345", rawAccount: "acct.xyz")
        XCTAssertEqual(c.tokens, ["abcdefgh2345": "abcdefgh2345.secret"])
        XCTAssertEqual(c.account, "acct.xyz")
        XCTAssertEqual(c.homeToken, "acct.xyz")
        XCTAssertTrue(c.isSignedIn)
    }

    func testSignedOut() {
        let c = Credentials(rawTokens: nil, rawCurrent: nil, rawAccount: nil)
        XCTAssertFalse(c.isSignedIn)
        XCTAssertNil(c.homeToken)
    }

    func testChooseJourney() {
        typealias S = HomeResponse.Space
        let spaces = [
            S(id: "old", name: nil, state: "final", startDate: "2026-11-01", endDate: "2026-11-30", hue: nil),
            S(id: "live1", name: nil, state: "live", startDate: "2026-12-01", endDate: "2026-12-31", hue: nil),
            S(id: "live2", name: nil, state: "live", startDate: "2026-12-01", endDate: "2026-12-31", hue: nil),
            S(id: "soon", name: nil, state: "lobby", startDate: "2027-01-01", endDate: "2027-01-31", hue: nil),
        ]
        let all: Set = ["old", "live1", "live2", "soon"]
        XCTAssertEqual(WidgetLoader.choose(spaces: spaces, current: "live2", haveTokenFor: all), "live2")
        XCTAssertEqual(WidgetLoader.choose(spaces: spaces, current: "old", haveTokenFor: all), "live1")
        XCTAssertEqual(WidgetLoader.choose(spaces: spaces, current: nil, haveTokenFor: ["soon", "old"]), "soon")
        XCTAssertEqual(WidgetLoader.choose(spaces: spaces, current: nil, haveTokenFor: ["old"]), "old")
        XCTAssertNil(WidgetLoader.choose(spaces: spaces, current: nil, haveTokenFor: []))
    }
}

final class ColorTests: XCTestCase {
    func testPlayerHueMatchesWeb() {
        // oklch(.66 .11 30), checked against the CSS formula: roughly rgb(205, 119, 105).
        let v = OKLCH.rgb(l: 0.66, c: 0.11, h: 30)
        XCTAssertEqual(v.r, 0.8027, accuracy: 0.002)
        XCTAssertEqual(v.g, 0.4672, accuracy: 0.002)
        XCTAssertEqual(v.b, 0.4134, accuracy: 0.002)
    }

    func testDayMath() {
        XCTAssertEqual(Day.between("2026-12-01", "2026-12-31"), 30)
        XCTAssertEqual(Day.adding(1, to: "2026-12-31"), "2027-01-01")
        XCTAssertEqual(Day.between("2026-03-07", "2026-03-09"), 2, "DST doesn't matter in UTC")
    }
}
