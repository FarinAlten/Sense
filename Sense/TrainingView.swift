import Foundation
import SwiftUI

struct TrainingView: View {
    @Environment(HealthAccessManager.self) private var health
    @State private var settings = false
    let isActive: Bool
    
    private var workouts: [HealthWorkout] { health.snapshot.workouts }
    
    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeading("Verlauf")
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
                            LazyVStack(spacing: 0) {
                                ForEach(workouts) { workout in
                                    workoutRow(workout)
                                    if workout.id != workouts.last?.id {
                                        Rectangle().fill(SensePalette.edge).frame(height: 1)
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .healthPanel(cornerRadius: 20)
                        }
                    }
                    
                }
                .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 112)
                .frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            .background(SensePalette.background.ignoresSafeArea())
            .navigationTitle("Training")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    SettingsGlassButton(inToolbar: true) { settings = true }
                }
            }
            .settingsSheet(isPresented: $settings)
            .task(id: isActive) {
                guard isActive else { return }
                await health.refresh()
            }
        }
    }
    
    private func sectionHeading(_ title: String) -> some View {
        Text(SenseLanguage.text(title)).font(.title3.weight(.semibold)).foregroundStyle(.primary)
    }
    
    private func workoutRow(_ workout: HealthWorkout) -> some View {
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
                Text(workout.durationMinutes.formatted(.number.precision(.fractionLength(0...0))))
                    .font(.title3.weight(.semibold).monospacedDigit()).foregroundStyle(.primary)
                Text("Min.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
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
