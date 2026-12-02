import Foundation
import SwiftUI

struct TrainingView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(HealthAccessManager.self) private var health
    @State private var settings = false
    @State private var selectedWorkout: HealthWorkout?
    let isActive: Bool
    
    private var workouts: [HealthWorkout] { health.snapshot.workouts }
    
    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    activityOverview
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeading("Trainingseinträge")
                        if workouts.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "figure.run")
                                    .font(.system(size: 30, weight: .medium))
                                    .foregroundStyle(SensePalette.accent)
                                Text("Keine Trainings")
                                    .font(.headline)
                                Text("In Apple Health sind keine Trainings gespeichert.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 22)
                            .healthCard(cornerRadius: 20)
                        } else {
                            ViewThatFits(in: .horizontal) {
                                LazyVGrid(columns: [GridItem(.flexible(), alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 14) {
                                    ForEach(workouts) { workout in
                                        workoutRow(workout)
                                            .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .top)))
                                    }
                                }
                                .frame(minWidth: 620, alignment: .leading)

                                LazyVStack(spacing: 10) {
                                    ForEach(workouts) { workout in
                                        workoutRow(workout)
                                            .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .top)))
                                    }
                                }
                            }
                        }
                    }
                    .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: workouts.count)

                }
                .padding(.horizontal, 20).padding(.top, 18)
                .padding(.bottom, horizontalSizeClass == .regular ? 24 : 112)
                .frame(maxWidth: horizontalSizeClass == .regular ? 960 : 680).frame(maxWidth: .infinity)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .background { TodayNatureBackdrop() }
            .navigationTitle("Training")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    SettingsGlassButton(inToolbar: true) { settings = true }
                }
            }
            .settingsSheet(isPresented: $settings)
            .sheet(item: $selectedWorkout) { workout in
                WorkoutDetailSheet(workout: workout)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(30)
                    .presentationBackground(.regularMaterial)
            }
            .task(id: isActive) {
                guard isActive else { return }
                await health.refresh()
            }
        }
    }
    
    private func sectionHeading(_ title: String) -> some View {
        Text(SenseLanguage.text(title)).font(.title3.weight(.semibold)).foregroundStyle(.primary)
    }

    private var activityOverview: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeading("Heutige Aktivität")
            if let summary = health.snapshot.activitySummary {
                HStack(spacing: 18) {
                    ActivityRingsGraphic(summary: summary)
                        .frame(width: 126, height: 126)
                        .accessibilityHidden(true)
                    VStack(spacing: 12) {
                        ActivityRingRow(title: "Bewegung", value: summary.moveKilocalories,
                                        goal: summary.moveGoalKilocalories, unit: "kcal", color: .pink)
                        ActivityRingRow(title: "Trainingsminuten", value: summary.exerciseMinutes,
                                        goal: summary.exerciseGoalMinutes, unit: "Min.", color: .green)
                        ActivityRingRow(title: "Stehstunden", value: summary.standHours,
                                        goal: summary.standGoalHours, unit: "Std.", color: .cyan)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
            } else {
                Label("Aktivitätsringe in Apple Health nicht verfügbar", systemImage: "figure.mixed.cardio")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .senseGlassCard(cornerRadius: 20)
    }
    
    private func workoutRow(_ workout: HealthWorkout) -> some View {
        Button { selectedWorkout = workout } label: {
            HStack(spacing: 13) {
                Image(systemName: symbol(for: workout.name))
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(SensePalette.accent)
                    .frame(width: 46, height: 46)
                    .background(SensePalette.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 5) {
                    Text(SenseLanguage.text(workout.name)).font(.body.weight(.semibold)).foregroundStyle(.primary)
                    Text(workout.startDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute().locale(SenseLanguage.locale)))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(Int(workout.durationMinutes.rounded()).formatted(.number.locale(SenseLanguage.locale)))
                        .font(.title3.weight(.semibold).monospacedDigit()).foregroundStyle(.primary)
                    Text("Min.").font(.caption).foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .senseGlassCard(cornerRadius: 18)
        }
        .buttonStyle(.sensePress)
        .accessibilityHint(SenseLanguage.text("Trainingsdetails anzeigen"))
    }
    
    private func symbol(for name: String) -> String {
        switch name {
        case "Laufen": "figure.run"
        case "Gehen": "figure.walk"
        case "Radfahren": "bicycle"
        case "Schwimmen": "figure.pool.swim"
        case "Krafttraining": "dumbbell.fill"
        case "Yoga": "figure.yoga"
        case "Wandern": "figure.hiking"
        case "Rudern": "figure.rower"
        case "Tanzen": "figure.dance"
        case "Tennis": "tennisball.fill"
        default: "figure.mixed.cardio"
        }
    }
}

private struct ActivityRingsGraphic: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let summary: HealthActivitySummary

    var body: some View {
        ZStack {
            ring(progress: progress(summary.moveKilocalories, summary.moveGoalKilocalories), color: .pink, inset: 0)
            ring(progress: progress(summary.exerciseMinutes, summary.exerciseGoalMinutes), color: .green, inset: 15)
            ring(progress: progress(summary.standHours, summary.standGoalHours), color: .cyan, inset: 30)
        }
    }

    private func ring(progress: Double, color: Color, inset: CGFloat) -> some View {
        Circle().stroke(color.opacity(0.18), lineWidth: 10)
            .overlay {
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .padding(inset)
            .animation(reduceMotion ? nil : .snappy(duration: 0.7), value: progress)
    }

    private func progress(_ value: Double, _ goal: Double) -> Double {
        guard goal > 0 else { return 0 }
        return min(max(value / goal, 0), 1)
    }
}

private struct ActivityRingRow: View {
    let title: String
    let value: Double
    let goal: Double
    let unit: String
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(SenseLanguage.text(title)).font(.caption.weight(.medium)).lineLimit(1)
            Spacer(minLength: 3)
            Text(goal > 0
                 ? "\(format(value)) / \(format(goal)) \(SenseLanguage.text(unit))"
                 : "\(format(value)) \(SenseLanguage.text(unit))")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .accessibilityElement(children: .combine)
    }

    private func format(_ value: Double) -> String {
        Int(value.rounded()).formatted(.number.locale(SenseLanguage.locale))
    }
}

private struct WorkoutDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let workout: HealthWorkout

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        Image(systemName: symbol(for: workout.name))
                            .font(.title2.weight(.medium))
                            .foregroundStyle(SensePalette.accent)
                            .frame(width: 54, height: 54)
                            .background(SensePalette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(SenseLanguage.text(workout.name)).font(.title3.weight(.semibold))
                            Text(workout.startDate.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute().locale(SenseLanguage.locale)))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .senseGlassCard()

                    VStack(spacing: 0) {
                        detailRow("Dauer", value: durationText(workout.durationMinutes), symbol: "timer")
                        if let distance = workout.distanceMeters {
                            Divider().padding(.leading, 48)
                            detailRow("Strecke", value: distanceText(distance), symbol: "point.topleft.down.to.point.bottomright.curvepath")
                        }
                        if let energy = workout.energyKilocalories {
                            Divider().padding(.leading, 48)
                            detailRow("Aktive Energie", value: "\(Int(energy.rounded()).formatted(.number.locale(SenseLanguage.locale))) kcal", symbol: "flame")
                        }
                    }
                    .senseGlassCard()
                }
                .padding(20)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .background { TodayNatureBackdrop() }
            .navigationTitle("Training")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(SenseLanguage.text("Schließen")) { dismiss() }
                }
            }
        }
    }

    private func detailRow(_ title: String, value: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(SensePalette.accent).frame(width: 26)
            Text(SenseLanguage.text(title)).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.body.monospacedDigit().weight(.medium))
        }
        .padding(.vertical, 11)
    }

    private func durationText(_ minutes: Double) -> String {
        let total = max(0, Int(minutes.rounded()))
        let hours = total / 60
        let remainder = total % 60
        if hours == 0 { return "\(remainder) \(SenseLanguage.text("Min."))" }
        if remainder == 0 { return "\(hours) \(SenseLanguage.text("Std."))" }
        return "\(hours) \(SenseLanguage.text("Std.")) \(remainder) \(SenseLanguage.text("Min."))"
    }

    private func distanceText(_ meters: Double) -> String {
        meters >= 1_000
            ? "\((meters / 1_000).formatted(.number.precision(.fractionLength(1)).locale(SenseLanguage.locale))) km"
            : "\(Int(meters.rounded())) m"
    }

    private func symbol(for name: String) -> String {
        switch name {
        case "Laufen": "figure.run"
        case "Gehen": "figure.walk"
        case "Radfahren": "bicycle"
        case "Schwimmen": "figure.pool.swim"
        case "Krafttraining": "dumbbell.fill"
        case "Yoga": "figure.yoga"
        case "Wandern": "figure.hiking"
        default: "figure.mixed.cardio"
        }
    }
}
