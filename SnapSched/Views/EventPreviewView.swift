import SwiftUI
import EventKit
import EventKitUI

struct EventPreviewView: View {

    @Environment(AppState.self) private var appState
    @State private var event: ExtractedEvent
    @State private var showCalendarEditor = false
    @State private var showAccessDeniedAlert = false

    init(event: ExtractedEvent) {
        _event = State(initialValue: event)
    }

    var body: some View {
        Form {
            // MARK: Core fields
            Section("Event") {
                LabeledContent("Title") {
                    TextField("Title", text: $event.title)
                        .multilineTextAlignment(.trailing)
                }

                startDateRow
                endDateRow
                recurrenceRow
            }

            // MARK: Location
            Section("Location") {
                TextField(
                    "Add location",
                    text: Binding(
                        get: { event.location ?? "" },
                        set: { event.location = $0.isEmpty ? nil : $0 }
                    )
                )
            }

            // MARK: Notes
            Section("Notes") {
                TextField(
                    "Add notes",
                    text: Binding(
                        get: { event.notes ?? "" },
                        set: { event.notes = $0.isEmpty ? nil : $0 }
                    ),
                    axis: .vertical
                )
                .lineLimit(3...)
            }

            // MARK: Raw OCR (collapsed)
            Section {
                DisclosureGroup("Show extracted text") {
                    Text(event.rawOCRText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Review Event")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Add to Calendar") {
                    Task { await requestCalendarAccess() }
                }
                .bold()
            }
        }
        .sheet(isPresented: $showCalendarEditor) {
            EKEventEditViewWrapper(
                event: appState.calendarService.makeEvent(from: event),
                eventStore: appState.calendarService.store
            )
        }
        .alert("Calendar Access Required", isPresented: $showAccessDeniedAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("SnapSchedule needs access to your calendars. Please allow it in Settings › Privacy & Security › Calendars.")
        }
    }

    // MARK: - Date rows

    @ViewBuilder
    private var startDateRow: some View {
        if let start = event.startDate {
            DatePicker(
                "Starts",
                selection: Binding(get: { start }, set: { event.startDate = $0 }),
                displayedComponents: [.date, .hourAndMinute]
            )
        } else {
            Button("Add Start Date") {
                event.startDate = Date()
            }
            .foregroundStyle(.tint)
        }
    }

    @ViewBuilder
    private var endDateRow: some View {
        if let end = event.endDate {
            DatePicker(
                "Ends",
                selection: Binding(get: { end }, set: { event.endDate = $0 }),
                displayedComponents: [.date, .hourAndMinute]
            )
        }
    }

    @ViewBuilder
    private var recurrenceRow: some View {
        if let freq = event.recurrenceFrequency {
            LabeledContent("Repeats") {
                HStack(spacing: 12) {
                    Text(recurrenceLabel(for: freq))
                        .foregroundStyle(.secondary)
                    Button {
                        event.recurrenceFrequency = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func recurrenceLabel(for frequency: String) -> String {
        switch frequency.lowercased() {
        case "daily":   return "Every Day"
        case "weekly":  return "Every Week"
        case "monthly": return "Every Month"
        case "yearly":  return "Every Year"
        default:        return frequency.capitalized
        }
    }

    // MARK: - Calendar access

    private func requestCalendarAccess() async {
        do {
            let granted = try await appState.calendarService.requestAccess()
            if granted {
                showCalendarEditor = true
            } else {
                showAccessDeniedAlert = true
            }
        } catch {
            showAccessDeniedAlert = true
        }
    }
}

// MARK: - EKEventEditViewController wrapper

struct EKEventEditViewWrapper: UIViewControllerRepresentable {

    let event: EKEvent
    let eventStore: EKEventStore
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(dismiss: dismiss)
    }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let vc = EKEventEditViewController()
        vc.event = event
        vc.eventStore = eventStore
        vc.editViewDelegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: EKEventEditViewController, context: Context) {}

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let dismiss: DismissAction

        init(dismiss: DismissAction) {
            self.dismiss = dismiss
        }

        func eventEditViewController(
            _ controller: EKEventEditViewController,
            didCompleteWith action: EKEventEditViewAction
        ) {
            dismiss()
        }
    }
}
