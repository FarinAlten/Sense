import AppIntents
import HealthKit
import SwiftUI
import WidgetKit

struct AddWaterFromWidgetIntent: AppIntent {
    static let title: LocalizedStringResource = "Wasser eintragen"
    static let description = IntentDescription("Fügt Wasser zu deinem Trinkprotokoll hinzu.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let entry = WidgetWaterLogEntry(amountMilliliters: 250)
        try WidgetWaterInbox.append(entry)
        WidgetCenter.shared.reloadTimelines(ofKind: "SenseWaterLockScreenWidget")
        WidgetCenter.shared.reloadTimelines(ofKind: "SenseWaterRectangularLockScreenWidget")

        do {
            try await saveToHealth(entry)
            return .result(dialog: "250 ml Wasser wurden eingetragen.")
        } catch {
            // The local log remains available to Sense and can be synced later from the app.
            return .result(dialog: "250 ml Wasser wurden in Sense eingetragen.")
        }
    }

    private func saveToHealth(_ entry: WidgetWaterLogEntry) async throws {
        guard HKHealthStore.isHealthDataAvailable(),
              let type = HKObjectType.quantityType(forIdentifier: .dietaryWater) else { return }

        let store = HKHealthStore()
        try await store.requestAuthorization(toShare: [type], read: [])

        let syncIdentifier = "sense.water.\(entry.id.uuidString)"
        let sample = HKQuantitySample(
            type: type,
            quantity: HKQuantity(unit: .literUnit(with: .milli), doubleValue: Double(entry.amountMilliliters)),
            start: entry.date,
            end: entry.date,
            metadata: [
                HKMetadataKeySyncIdentifier: syncIdentifier,
                HKMetadataKeySyncVersion: 1
            ]
        )
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            store.save(sample) { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: WidgetWaterIntentError.saveFailed)
                }
            }
        }
    }
}

private enum WidgetWaterIntentError: Error {
    case saveFailed
}

private struct WaterWidgetEntry: TimelineEntry {
    let date: Date
    let consumedMilliliters: Int
}

private struct WaterWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> WaterWidgetEntry {
        WaterWidgetEntry(date: .now, consumedMilliliters: 0)
    }

    func getSnapshot(in context: Context, completion: @escaping (WaterWidgetEntry) -> Void) {
        completion(currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WaterWidgetEntry>) -> Void) {
        let entry = currentEntry()
        let nextDay = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now))
            ?? .now.addingTimeInterval(86_400)
        completion(Timeline(entries: [entry], policy: .after(nextDay)))
    }

    private func currentEntry() -> WaterWidgetEntry {
        WaterWidgetEntry(date: .now, consumedMilliliters: WidgetWaterInbox.todayTotal())
    }
}

private struct WaterCircularWidgetView: View {
    let consumedMilliliters: Int

    var body: some View {
        Button(intent: AddWaterFromWidgetIntent()) {
            VStack(spacing: 1) {
                Image(systemName: "drop.fill")
                    .widgetAccentedRenderingMode(.fullColor)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text("\(consumedMilliliters)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded).monospacedDigit())
                    Text("ml")
                        .font(.system(size: 7, weight: .semibold))
                }
                .foregroundStyle(.primary)
                .widgetAccentable(false)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            }
            .containerRelativeFrame(.horizontal) { width, _ in width }
            .containerRelativeFrame(.vertical) { height, _ in height }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(consumedMilliliters) Milliliter heute getrunken. 250 Milliliter Wasser hinzufügen.")
    }
}

private struct WaterRectangularWidgetView: View {
    let consumedMilliliters: Int

    var body: some View {
        Button(intent: AddWaterFromWidgetIntent()) {
            HStack(spacing: 8) {
                Image(systemName: "drop.fill")
                    .widgetAccentedRenderingMode(.fullColor)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.primary)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Heute")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .widgetAccentable(false)
                    Text("\(consumedMilliliters) ml")
                        .font(.headline.weight(.bold).monospacedDigit())
                        .foregroundStyle(.primary)
                        .widgetAccentable(false)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 2)
                Text("+250 ml")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.primary)
                    .widgetAccentable()
            }
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(consumedMilliliters) Milliliter heute getrunken. 250 Milliliter Wasser hinzufügen.")
    }
}

struct SenseWaterLockScreenWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SenseWaterLockScreenWidget", provider: WaterWidgetProvider()) { entry in
            WaterCircularWidgetView(consumedMilliliters: entry.consumedMilliliters)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Wasser eintragen")
        .description("Trage Wasser direkt vom Sperrbildschirm ein.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct SenseWaterRectangularLockScreenWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SenseWaterRectangularLockScreenWidget", provider: WaterWidgetProvider()) { entry in
            WaterRectangularWidgetView(consumedMilliliters: entry.consumedMilliliters)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Wasser eintragen")
        .description("Trage 250 ml Wasser direkt vom Sperrbildschirm ein.")
        .supportedFamilies([.accessoryRectangular])
    }
}

@main
struct SenseWidgetsBundle: WidgetBundle {
    var body: some Widget {
        SenseWaterLockScreenWidget()
        SenseWaterRectangularLockScreenWidget()
    }
}
