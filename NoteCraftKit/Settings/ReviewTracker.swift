import Foundation

/// Decides when to ask for an App Store rating and remembers the counts it needs in the user defaults of this device.
///
/// It asks only when NoteCraft has been in use for at least a week, on at least four different days, not yet in this
/// version and not within 120 days of the last request. The system decides on top whether the dialog appears.
public final class ReviewTracker {
    public static let minimumDaysSinceFirstUse = 7
    public static let minimumUsageDays = 4
    public static let minimumDaysBetweenRequests = 120
    public static let usageDayLimit = 30
    public static let disablingArgument = "DisablesReviewPrompt"
    public static let writeReviewURL = URL(string: "https://apps.apple.com/app/id6826160493?action=write-review")!

    enum Key {
        static let firstUse = "ReviewFirstUseDate"
        static let usageDays = "ReviewUsageDays"
        static let lastRequestDate = "ReviewLastRequestDate"
        static let lastRequestVersion = "ReviewLastRequestVersion"
    }

    private let defaults: UserDefaults
    private let version: String
    private let calendar: Calendar

    public init(defaults: UserDefaults = .standard, version: String, calendar: Calendar = .current) {
        self.defaults = defaults
        self.version = version
        self.calendar = calendar
    }

    /// Whether requests are switched off, as UI tests and screenshot runs do with `-DisablesReviewPrompt YES`.
    public var isDisabled: Bool {
        defaults.bool(forKey: Self.disablingArgument)
    }

    /// The days on which the app was used, as `yyyy-MM-dd`, at most the last thirty.
    public var usageDays: [String] {
        defaults.stringArray(forKey: Key.usageDays) ?? []
    }

    /// Notes that the app was used on the day of `date`; the first call also remembers the first use.
    public func recordUse(on date: Date = Date()) {
        if defaults.object(forKey: Key.firstUse) == nil {
            defaults.set(date, forKey: Key.firstUse)
        }
        let day = dayName(of: date)
        var days = usageDays
        guard !days.contains(day) else { return }
        days.append(day)
        defaults.set(Array(days.suffix(Self.usageDayLimit)), forKey: Key.usageDays)
    }

    /// Whether every condition for a request holds on `date`.
    public func isDue(on date: Date = Date()) -> Bool {
        guard !isDisabled,
              let firstUse = defaults.object(forKey: Key.firstUse) as? Date,
              days(from: firstUse, to: date) >= Self.minimumDaysSinceFirstUse,
              usageDays.count >= Self.minimumUsageDays,
              defaults.string(forKey: Key.lastRequestVersion) != version else { return false }
        if let lastRequest = defaults.object(forKey: Key.lastRequestDate) as? Date,
           days(from: lastRequest, to: date) < Self.minimumDaysBetweenRequests {
            return false
        }
        return true
    }

    /// Remembers that the app asked on `date` in this version.
    public func recordRequest(on date: Date = Date()) {
        defaults.set(date, forKey: Key.lastRequestDate)
        defaults.set(version, forKey: Key.lastRequestVersion)
    }

    private func dayName(of date: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }

    private func days(from start: Date, to end: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end)).day ?? 0
    }
}
