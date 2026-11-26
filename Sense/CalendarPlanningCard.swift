import SwiftUI

struct CalendarPlanningCard: View {
    @Environment(CalendarAccessManager.self) private var calendar
    @AppStorage("healthy.calendarContextEnabled") private var isEnabled = false
    @AppStorage("healthy.sleepGoalHours") private var sleepGoalHours = 8.0
    @AppStorage("healthy.wakeLeadMinutes") private var wakeLeadMinutes = 120

    private var morningEvent: CalendarEventContext? {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) ?? .now
        let noon = Calendar.current.date(byAdding: .hour, value: 12, to: tomorrow) ?? tomorrow
        return calendar.events.first { $0.start >= tomorrow && $0.start < noon }
    }

    var body: some View {
        if isEnabled && calendar.hasAccess {
            VStack(alignment: .leading, spacing: 12) {
                Label("Dein Kalender", systemImage: "calendar")
                    .font(.headline)
                if let morningEvent {
                    let wakeTime = Calendar.current.date(byAdding: .minute, value: -wakeLeadMinutes, to: morningEvent.start) ?? morningEvent.start
                    let bedtime = Calendar.current.date(byAdding: .minute, value: -Int(sleepGoalHours * 60), to: wakeTime) ?? wakeTime
                    VStack(alignment: .leading, spacing: 6) {
                        Text(morningEvent.title)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(2)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 24) {
                                timeItem("Aufstehen", symbol: "sunrise", time: wakeTime)
                                timeItem("Bettzeit", symbol: "bed.double", time: bedtime)
                            }
                            VStack(alignment: .leading, spacing: 10) {
                                timeItem("Aufstehen", symbol: "sunrise", time: wakeTime)
                                timeItem("Bettzeit", symbol: "bed.double", time: bedtime)
                            }
                        }
                    }
                } else {
                    Text("\(SenseLanguage.text("Morgen Vormittag ist frei")) · \(SenseLanguage.text("Schlafziel")) \(sleepGoalHours.formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(1)))) \(SenseLanguage.text("Std."))")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(calendar.events.filter { $0.id != morningEvent?.id }.prefix(3)) { event in
                    HStack(spacing: 8) {
                        Text(event.start.formatted(.dateTime.weekday(.abbreviated).hour().minute().locale(SenseLanguage.locale)))
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        Text(event.title).font(.caption).lineLimit(2)
                    }
                }
            }
            .healthCard()
        }
    }

    private func timeItem(_ title: String, symbol: String, time: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(SenseLanguage.text(title), systemImage: symbol)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(SenseLanguage.time(time))
                .font(.system(.title3, weight: .medium))
                .monospacedDigit()
        }
    }
}
