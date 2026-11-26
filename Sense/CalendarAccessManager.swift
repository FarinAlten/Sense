import EventKit
import Foundation
import Observation

struct CalendarEventContext: Identifiable, Sendable {
    let id: String
    let title: String
    let start: Date
    let end: Date
}

@MainActor
@Observable
final class CalendarAccessManager {
    static let shared = CalendarAccessManager()
    private let store = EKEventStore()
    private(set) var events: [CalendarEventContext] = []
    private(set) var hasAccess = false

    func requestAccess() async throws {
        guard try await store.requestFullAccessToEvents() else { throw CalendarAccessError.denied }
        hasAccess = true
        await refresh()
    }

    func refresh() async {
        hasAccess = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        guard hasAccess else { events = []; return }
        let start = Date.now
        let end = Calendar.current.date(byAdding: .day, value: 8, to: start) ?? start.addingTimeInterval(691200)
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        events = store.events(matching: predicate)
            .filter { !$0.isAllDay }
            .sorted { $0.startDate < $1.startDate }
            .prefix(20)
            .map { CalendarEventContext(id: $0.eventIdentifier ?? UUID().uuidString, title: $0.title ?? "Termin", start: $0.startDate, end: $0.endDate) }
    }

    func clear() {
        events = []
        hasAccess = false
    }

    func context(targetSleepHours: Double, wakeLeadMinutes: Int) -> String {
        guard hasAccess, !events.isEmpty else { return "" }
        let locale = SenseLanguage.locale
        let eventLines = events.prefix(8).map {
            "\($0.start.formatted(.dateTime.weekday(.wide).hour().minute().locale(locale))): \($0.title)"
        }
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) ?? .now
        let morningEnd = Calendar.current.date(byAdding: .hour, value: 12, to: tomorrow) ?? tomorrow
        let nextMorningEvent = events.first { $0.start >= tomorrow && $0.start < morningEnd }
        let wakeTime = nextMorningEvent.flatMap {
            Calendar.current.date(byAdding: .minute, value: -wakeLeadMinutes, to: $0.start)
        }
        let bedtime = wakeTime.flatMap {
            Calendar.current.date(byAdding: .minute, value: -Int(targetSleepHours * 60), to: $0)
        }
        let sleepLine = if let event = nextMorningEvent, let wakeTime, let bedtime {
            "Erster Termin morgen: \(event.title) um \(event.start.formatted(.dateTime.hour().minute().locale(locale))). Gewünschter Vorlauf: \(wakeLeadMinutes) Minuten. Daraus ergibt sich eine Aufstehzeit gegen \(wakeTime.formatted(.dateTime.hour().minute().locale(locale))) und bei \(targetSleepHours.formatted(.number.locale(locale).precision(.fractionLength(1)))) Stunden Schlaf eine Bettzeit gegen \(bedtime.formatted(.dateTime.hour().minute().locale(locale)))."
        } else {
            "Kein Termin am Morgen von morgen gefunden; keine Bettzeit aus dem Kalender ableiten."
        }
        return "Kommende Kalendertermine (nur lokal bereitgestellt): \(eventLines.joined(separator: "; ")). \(sleepLine)"
    }
}

private enum CalendarAccessError: LocalizedError {
    case denied
    var errorDescription: String? { SenseLanguage.text("Kalenderzugriff wurde nicht erteilt.") }
}
