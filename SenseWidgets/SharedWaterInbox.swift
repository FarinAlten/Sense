import Foundation

struct WidgetWaterLogEntry: Codable, Identifiable {
    let id: UUID
    let amountMilliliters: Int
    let date: Date

    init(id: UUID = UUID(), amountMilliliters: Int, date: Date = .now) {
        self.id = id
        self.amountMilliliters = amountMilliliters
        self.date = date
    }
}

enum WidgetWaterInbox {
    static let appGroupIdentifier = "group.com.farinaltenhoener.Senseaihealth"
    private static let todayKey = "water.today.identifier"
    private static let totalKey = "water.today.milliliters"

    private static var directoryURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)?
            .appendingPathComponent("WaterInbox", isDirectory: true)
    }

    static func append(_ entry: WidgetWaterLogEntry) throws {
        guard let directoryURL else { throw InboxError.unavailable }
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let destination = directoryURL.appendingPathComponent("\(entry.id.uuidString).json")
        try JSONEncoder().encode(entry).write(to: destination, options: [.atomic, .completeFileProtection])
        addToTodayTotal(entry.amountMilliliters, at: entry.date)
    }

    static func todayTotal(at date: Date = .now) -> Int {
        guard let defaults = UserDefaults(suiteName: appGroupIdentifier),
              defaults.string(forKey: todayKey) == dayIdentifier(for: date) else { return 0 }
        return defaults.integer(forKey: totalKey)
    }

    static func setTodayTotal(_ milliliters: Int, at date: Date = .now) {
        guard let defaults = UserDefaults(suiteName: appGroupIdentifier) else { return }
        defaults.set(dayIdentifier(for: date), forKey: todayKey)
        defaults.set(max(0, milliliters), forKey: totalKey)
    }

    private static func addToTodayTotal(_ milliliters: Int, at date: Date) {
        let currentTotal = todayTotal(at: date)
        setTodayTotal(currentTotal + max(0, milliliters), at: date)
    }

    private static func dayIdentifier(for date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(components.year ?? 0)-\(String(format: "%02d", components.month ?? 0))-\(String(format: "%02d", components.day ?? 0))"
    }

    static func load() -> [WidgetWaterLogEntry] {
        guard let directoryURL,
              let urls = try? FileManager.default.contentsOfDirectory(
                at: directoryURL,
                includingPropertiesForKeys: nil
              ) else { return [] }

        return urls.compactMap { url in
            guard url.pathExtension == "json",
                  let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(WidgetWaterLogEntry.self, from: data)
        }
    }

    static func remove(ids: Set<UUID>) {
        guard let directoryURL else { return }
        for id in ids {
            try? FileManager.default.removeItem(at: directoryURL.appendingPathComponent("\(id.uuidString).json"))
        }
    }

    private enum InboxError: Error {
        case unavailable
    }
}
