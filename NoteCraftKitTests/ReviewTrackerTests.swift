import Foundation
import Testing
@testable import NoteCraftKit

struct ReviewTrackerTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func makeDefaults() -> UserDefaults {
        let name = "ReviewTrackerTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func day(_ offset: Int, hour: Int = 10) -> Date {
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: hour))!
        return calendar.date(byAdding: .day, value: offset, to: start)!
    }

    @Test func asksAfterAWeekOnFourDays() {
        let tracker = ReviewTracker(defaults: makeDefaults(), version: "1.4.0", calendar: calendar)
        for offset in [0, 1, 2] {
            tracker.recordUse(on: day(offset))
        }
        #expect(!tracker.isDue(on: day(8)))
        tracker.recordUse(on: day(3))
        #expect(!tracker.isDue(on: day(6)))
        #expect(tracker.isDue(on: day(7)))
    }

    @Test func countsDaysNotLaunches() {
        let tracker = ReviewTracker(defaults: makeDefaults(), version: "1.4.0", calendar: calendar)
        for hour in [8, 12, 18, 23] {
            tracker.recordUse(on: day(0, hour: hour))
        }
        #expect(tracker.usageDays == ["2026-12-01"])
        #expect(!tracker.isDue(on: day(10)))
    }

    @Test func asksOncePerVersionAndWaitsBetweenRequests() {
        let defaults = makeDefaults()
        let tracker = ReviewTracker(defaults: defaults, version: "1.4.0", calendar: calendar)
        for offset in 0..<4 {
            tracker.recordUse(on: day(offset))
        }
        #expect(tracker.isDue(on: day(10)))
        tracker.recordRequest(on: day(10))
        #expect(!tracker.isDue(on: day(200)))

        let nextVersion = ReviewTracker(defaults: defaults, version: "1.5.0", calendar: calendar)
        #expect(!nextVersion.isDue(on: day(129)))
        #expect(nextVersion.isDue(on: day(130)))
    }

    @Test func keepsTheLastThirtyDaysAndCanBeSwitchedOff() {
        let defaults = makeDefaults()
        let tracker = ReviewTracker(defaults: defaults, version: "1.4.0", calendar: calendar)
        for offset in 0..<40 {
            tracker.recordUse(on: day(offset))
        }
        #expect(tracker.usageDays.count == ReviewTracker.usageDayLimit)
        #expect(tracker.usageDays.last == "2027-01-09")
        #expect(tracker.isDue(on: day(40)))
        defaults.set(true, forKey: ReviewTracker.disablingArgument)
        #expect(tracker.isDisabled)
        #expect(!tracker.isDue(on: day(40)))
        #expect(ReviewTracker.writeReviewURL.absoluteString.hasSuffix("id6826160493?action=write-review"))
    }
}
