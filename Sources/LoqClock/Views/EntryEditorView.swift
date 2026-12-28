import SwiftUI

struct EntryEditorView: View {
    let day: LocalDay
    let settings: AppSettings
    let existingEntry: WorkDayEntry?
    let calendar: Calendar
    let onCancel: () -> Void
    let onDeleteDay: () -> Void
    let onSave: (WorkDayEntry) -> Void

    @State private var sessions: [WorkSessionDraft]
    @State private var targetWorkDurationMinutes: Int
    @State private var lunchDurationMinutes: Int
    @State private var notes: String
    @State private var isExplicitEmptyDay: Bool
    @State private var validationMessage: String?
    @State private var showsLastSessionDeletionAlert = false

    private let validator: WorkDayEntryValidator

    init(
        day: LocalDay,
        settings: AppSettings,
        existingEntry: WorkDayEntry?,
        calendar: Calendar,
        onCancel: @escaping () -> Void,
        onDeleteDay: @escaping () -> Void,
        onSave: @escaping (WorkDayEntry) -> Void
    ) {
        self.day = day
        self.settings = settings
        self.existingEntry = existingEntry
        self.calendar = calendar
        self.onCancel = onCancel
        self.onDeleteDay = onDeleteDay
        self.onSave = onSave
        self.validator = WorkDayEntryValidator(calendar: calendar)

        let baseline = day.date(in: calendar) ?? .now
        let defaultStart = calendar.date(
            bySettingHour: 9,
            minute: 0,
            second: 0,
            of: baseline
        ) ?? baseline
        let defaultEnd = calendar.date(
            byAdding: .minute,
            value: settings.defaultTargetWorkDurationMinutes + settings.defaultLunchDurationMinutes,
            to: defaultStart
        ) ?? defaultStart

        _sessions = State(
            initialValue: existingEntry?.sessions.map {
                WorkSessionDraft(session: $0, fallbackEndTime: defaultEnd)
            } ?? []
        )
        _targetWorkDurationMinutes = State(initialValue: existingEntry?.targetWorkDurationMinutes ?? settings.defaultTargetWorkDurationMinutes)
        _lunchDurationMinutes = State(initialValue: existingEntry?.lunchDurationMinutes ?? settings.defaultLunchDurationMinutes)
        _notes = State(initialValue: existingEntry?.notes ?? "")
        _isExplicitEmptyDay = State(initialValue: existingEntry?.isExplicitEmptyDay ?? false)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Edit Today")
                    .font(.title3.weight(.semibold))

                Spacer()

                Button("Close") {
                    onCancel()
                }
            }

            SessionListEditorView(
                sessions: $sessions,
                day: day,
                calendar: calendar,
                defaultDurationMinutes: targetWorkDurationMinutes + lunchDurationMinutes,
                onDeleteLastSession: {
                    showsLastSessionDeletionAlert = true
                }
            )

            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    DurationAdjusterRow(
                        title: "Target Work",
                        minutes: $targetWorkDurationMinutes,
                        range: 0...960
                    )

                    BreakPlanEditor(
                        plannedMinutes: $lunchDurationMinutes,
                        sessions: sessions,
                        day: day,
                        calendar: calendar,
                        showsSingleSessionBreakHint: showsSingleSessionBreakHint
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Notes")
                        .font(.headline)

                    TextField("Optional note", text: $notes)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Text("Changes are saved automatically.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            if let validationMessage {
                Text(validationMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()

                Button("Done") {
                    onCancel()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .alert("Delete the last session?", isPresented: $showsLastSessionDeletionAlert) {
            Button("Delete Day", role: .destructive) {
                onDeleteDay()
                onCancel()
            }

            Button("Keep Empty Day") {
                sessions.removeAll()
                isExplicitEmptyDay = true
                persist()
            }

            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can remove the whole day, or keep it as an explicit empty day with 0 worked, 0 expected, and 0 balance.")
        }
        .onChange(of: sessions) { _, _ in
            if !sessions.isEmpty {
                isExplicitEmptyDay = false
            }
            persist()
        }
        .onChange(of: targetWorkDurationMinutes) { _, newValue in
            targetWorkDurationMinutes = max(0, min(960, newValue))
            persist()
        }
        .onChange(of: lunchDurationMinutes) { _, newValue in
            lunchDurationMinutes = max(0, min(240, newValue))
            persist()
        }
        .onChange(of: notes) { _, _ in
            persist()
        }
    }

    private func persist() {
        let entry = makeEntry()
        if let issue = validator.blockingEditorIssue(for: entry) {
            validationMessage = issue.message
            return
        }

        validationMessage = nil
        onSave(entry)
    }

    private func makeEntry() -> WorkDayEntry {
        WorkDayEntry(
            id: existingEntry?.id ?? UUID(),
            date: day,
            targetWorkDurationMinutes: targetWorkDurationMinutes,
            lunchDurationMinutes: lunchDurationMinutes,
            additionalBreaks: [],
            notes: WorkDayNote.sanitized(notes),
            sessions: sessions
                .map { $0.makeSession(for: day) }
                .sorted { $0.startTimestamp < $1.startTimestamp },
            isExplicitEmptyDay: sessions.isEmpty && isExplicitEmptyDay,
            createdAt: existingEntry?.createdAt ?? .now,
            updatedAt: .now
        )
    }

    private var showsSingleSessionBreakHint: Bool {
        guard sessions.count == 1,
              let session = sessions.first,
              session.hasEndTime,
              lunchDurationMinutes > 0 else {
            return false
        }

        let start = TimeNormalizer.roundedDownToMinute(session.startTime)
        let end = TimeNormalizer.roundedUpToMinuteIfNeeded(session.endTime)
        let durationMinutes = Int(end.timeIntervalSince(start) / 60)
        return durationMinutes > 0 && durationMinutes < settings.liveBreakDeductionThresholdMinutes
    }
}

struct DurationAdjusterRow: View {
    let title: String
    @Binding var minutes: Int
    let range: ClosedRange<Int>

    private let deltas = [-15, -1, 1, 15]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.headline)

                Spacer()

                Text(durationText(minutes))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                ForEach(deltas, id: \.self) { delta in
                    Button(buttonLabel(for: delta)) {
                        minutes = min(range.upperBound, max(range.lowerBound, minutes + delta))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }

    private func buttonLabel(for delta: Int) -> String {
        delta > 0 ? "+\(delta)m" : "\(delta)m"
    }

    private func durationText(_ minutes: Int) -> String {
        let hours = minutes / 60
        let remainder = minutes % 60

        if remainder == 0 {
            return "\(hours)h"
        }

        return "\(hours)h \(remainder)m"
    }
}
