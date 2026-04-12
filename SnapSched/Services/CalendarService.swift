import EventKit
import CoreLocation

@MainActor
final class CalendarService {

    let store = EKEventStore()

    /// Requests full calendar access. Returns true if granted.
    func requestAccess() async throws -> Bool {
        try await store.requestFullAccessToEvents()
    }

    /// Builds a pre-populated EKEvent from an ExtractedEvent.
    /// Sets EKStructuredLocation (with coordinates) when available so Calendar
    /// can show a map pin and travel time — not just a plain text string.
    /// Does NOT save to the store; the caller presents EKEventEditViewController.
    func makeEvent(from extracted: ExtractedEvent) -> EKEvent {
        let event = EKEvent(eventStore: store)
        event.title = extracted.title
        event.notes = extracted.notes

        let start = extracted.startDate ?? Date()
        event.startDate = start
        event.endDate = extracted.endDate ?? start.addingTimeInterval(3600)
        event.calendar = store.defaultCalendarForNewEvents

        if let freq = extracted.recurrenceFrequency {
            let ekFreq: EKRecurrenceFrequency
            switch freq.lowercased() {
            case "daily":   ekFreq = .daily
            case "monthly": ekFreq = .monthly
            case "yearly":  ekFreq = .yearly
            default:        ekFreq = .weekly
            }
            event.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: ekFreq, interval: 1, end: nil))
        }

        if let lat = extracted.locationLatitude,
           let lon = extracted.locationLongitude {
            // Structured location — Calendar shows map, travel time, directions.
            let structured = EKStructuredLocation(title: extracted.location ?? "")
            structured.geoLocation = CLLocation(latitude: lat, longitude: lon)
            event.structuredLocation = structured
        } else if let text = extracted.location {
            // Coordinates unavailable — fall back to plain text so at least
            // something appears in the location field.
            event.location = text
        }

        return event
    }
}
