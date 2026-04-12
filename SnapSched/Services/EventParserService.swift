import FoundationModels
import Foundation
import MapKit

// MARK: - Structured output schema for the on-device LLM

@Generable
struct CalendarEventDetails {
    @Guide(description: """
        Short event title in title case, 2–5 words. Use the actual event name from the text. \
        Do NOT include dates, times, or location in the title. \
        Strip hosting/promotional language: "presents", "invites you to", "welcomes", "featuring", "hosted by". \
        Strip voice meta-phrases: "add an event for", "remind me about", "create a reminder for", "schedule a". \
        Examples: "Summer Concert", "Team Meeting", "Soccer Game", "Birthday Party", "Annual Gala".
        """)
    var title: String

    @Guide(description: """
        Event start date and time. Format: "yyyy-MM-dd'T'HH:mm:ss" (24-hour, no timezone). \
        When the text shows a time range like "9-2AM" or "8AM-4PM", this is the FIRST time in the range. \
        AM/PM inference rule: if only the last time in a range has an AM/PM suffix (e.g. "9-2AM"), \
        apply that suffix to the first time too, then check if the result makes chronological sense. \
        If it does not (start would be after end, or the gap would be unreasonably long), \
        flip the first time to the opposite period. \
        Example: "9-2AM" → first try 9AM–2AM (17 hrs, unreasonable) → flip to 9PM–2AM (5 hrs, correct). \
        Example: "8AM-4PM" → 8AM is explicit, use as-is. \
        Nil if no time found.
        """)
    var startDateISO: String?

    @Guide(description: """
        Event end date and time. Format: "yyyy-MM-dd'T'HH:mm:ss" (24-hour, no timezone). \
        Always populate this when the text contains a time range (e.g. "9-2AM", "8AM-4PM", "7PM-10PM", "9PM–2AM"). \
        The end time is the SECOND time in the range. \
        If the end time is earlier in the day than the start time, the event ends the next day — \
        add one day to the end date accordingly (e.g. start 2026-06-15T21:00:00, end 2026-06-16T02:00:00). \
        Nil only if no end time is present at all.
        """)
    var endDateISO: String?

    @Guide(description: "Venue or place name only — no address. E.g. \"Dublin High School\" or \"The Ryman Auditorium\". Nil if not mentioned.")
    var locationName: String?

    @Guide(description: "Full street address found in the text, in this order with no extra commas: street number and name, city, state, ZIP, country. E.g. \"8151 Village Pkwy, Dublin, CA 94568, United States\". Nil if a full address is not present in the text.")
    var locationAddress: String?

    @Guide(description: "Any additional notes: organiser, ticket info, dress code, etc. Nil if nothing extra.")
    var notes: String?

    @Guide(description: """
        Recurrence frequency if the event repeats. Must be exactly one of: "daily", "weekly", "monthly", "yearly". \
        Nil if the event does not repeat or recurrence is unclear. \
        Examples: "every Tuesday" → "weekly", "monthly meeting" → "monthly", "annual gala" → "yearly", \
        "daily standup" → "daily". A one-time event → nil.
        """)
    var recurrenceFrequency: String?
}

// MARK: - Service

actor EventParserService {

    // Primary: "2026-06-15T19:00:00" — the format we ask the model to produce
    private let localDateTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f
    }()

    // Fallback: "2026-06-15 19:00:00" (space instead of T)
    private let localDateTimeSpaceFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    // Fallback: "2026-06-15T19:00:00Z" or "…+05:00" (with timezone)
    private let isoWithTimezone: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    // Fallback: "2026-06-15" (date only)
    private let isoDateOnly: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate]
        return f
    }()

    /// Parse calendar event details from raw OCR text using the on-device Foundation Models LLM.
    func parseEvent(from ocrText: String) async throws -> ExtractedEvent {
        switch SystemLanguageModel.default.availability {
        case .available:
            break
        case .unavailable(let reason):
            throw ParserError.modelNotAvailable(reason)
        }

        let session = LanguageModelSession()
        let todayString = isoWithTimezone.string(from: Date())

        let prompt = """
        Today is \(todayString).

        Extract calendar event details from the text below.

        Date/time rules:
        - Format: "yyyy-MM-dd'T'HH:mm:ss", 24-hour clock, no timezone suffix.
        - Resolve relative dates ("next Friday", "this Saturday") using today's date above.
        - Time ranges (e.g. "9-2AM", "8AM-4PM", "7PM-10PM"):
            • Always extract BOTH start and end times.
            • When only the last time has an AM/PM suffix, apply it to both times first.
              Then verify: if start ≥ end or the duration is unreasonably long (>12 hrs for a typical event),
              flip the first time to the opposite AM/PM.
              Example: "9-2AM" → try 9AM–2AM (17 hrs, too long) → correct answer is 9PM–2AM.
            • If the end time is numerically earlier than the start time, the event crosses midnight:
              add one day to the end date.

        Location rules:
        - Separate place name (locationName) from street address (locationAddress).
        - If only a place name appears with no street address, set locationAddress to nil.

        Recurrence rules:
        - Set recurrenceFrequency to "daily", "weekly", "monthly", or "yearly" only when the text
          explicitly signals repetition (e.g. "every Tuesday", "weekly", "monthly meeting", "annual").
        - Leave nil for one-time events.

        - If a field is absent, return nil.

        Text:
        \(ocrText)
        """

        let response = try await session.respond(
            to: prompt,
            generating: CalendarEventDetails.self
        )

        let details = response.content
        let (locationText, lat, lon) = await resolveLocation(
            name: clean(details.locationName),
            address: clean(details.locationAddress)
        )
        let startDate = parseISO(clean(details.startDateISO))
        let endDate   = crossMidnightAdjusted(
            start: startDate,
            end: parseISO(clean(details.endDateISO))
        )
        return ExtractedEvent(
            title: clean(details.title) ?? details.title,
            startDate: startDate,
            endDate: endDate,
            location: locationText,
            locationLatitude: lat,
            locationLongitude: lon,
            notes: clean(details.notes),
            recurrenceFrequency: clean(details.recurrenceFrequency),
            rawOCRText: ocrText
        )
    }

    /// Resolves the final location display text and map coordinates.
    /// Always geocodes so partial addresses get completed.
    /// Falls back to raw OCR text (no coordinates) only if geocoding fails.
    private func resolveLocation(
        name: String?,
        address: String?
    ) async -> (text: String?, latitude: Double?, longitude: Double?) {
        let trimmedName    = name?.trimmingCharacters(in: .whitespaces).nilIfEmpty
        let trimmedAddress = address?.trimmingCharacters(in: .whitespaces).nilIfEmpty

        guard trimmedName != nil || trimmedAddress != nil else { return (nil, nil, nil) }

        let geocodeQuery: String = {
            switch (trimmedName, trimmedAddress) {
            case (let n?, let a?): return "\(n) \(a)"
            case (nil,   let a?): return a
            case (let n?, nil):   return n
            default: return ""
            }
        }()

        if let resolved = await LocationService.resolveAddress(for: geocodeQuery) {
            let displayText = trimmedName.map { "\($0)\n\(resolved.displayText)" }
                ?? resolved.displayText
            return (displayText, resolved.coordinate.latitude, resolved.coordinate.longitude)
        }

        // Geocoding failed — no coordinates available.
        switch (trimmedName, trimmedAddress) {
        case (let n?, let a?): return ("\(n)\n\(a)", nil, nil)
        case (nil,   let a?): return (a, nil, nil)
        case (let n?, nil):   return (n, nil, nil)
        default: return (nil, nil, nil)
        }
    }

    /// If the model forgot to roll the end date forward past midnight, fix it here.
    /// E.g. start = 21:00, end = 02:00 same day → end becomes 02:00 next day.
    private func crossMidnightAdjusted(start: Date?, end: Date?) -> Date? {
        guard let start, let end else { return end }
        guard end < start else { return end }
        return Calendar.current.date(byAdding: .day, value: 1, to: end)
    }

    /// Converts LLM literal strings like "nil", "null", "none", "n/a" to Swift nil,
    /// and trims whitespace. Returns nil for blank strings too.
    private func clean(_ string: String?) -> String? {
        guard let s = string else { return nil }
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        switch trimmed.lowercased() {
        case "", "nil", "null", "none", "n/a", "na", "unknown":
            return nil
        default:
            return trimmed
        }
    }

    private func parseISO(_ string: String?) -> Date? {
        guard let string, !string.isEmpty else { return nil }
        return localDateTimeFormatter.date(from: string)
            ?? localDateTimeSpaceFormatter.date(from: string)
            ?? isoWithTimezone.date(from: string)
            ?? isoDateOnly.date(from: string)
    }

    // MARK: - Errors

    enum ParserError: LocalizedError {
        case modelNotAvailable(SystemLanguageModel.Availability.UnavailableReason)

        var errorDescription: String? {
            switch self {
            case .modelNotAvailable(let reason):
                switch reason {
                case .appleIntelligenceNotEnabled:
                    return "Apple Intelligence is not enabled. Go to Settings › Apple Intelligence & Siri to turn it on."
                case .modelNotReady:
                    return "The Apple Intelligence model is still downloading. Please try again in a few minutes."
                case .deviceNotEligible:
                    return "This device does not support Apple Intelligence. A device with an A17 Pro or M1 chip or later is required."
                @unknown default:
                    return "Apple Intelligence is not available on this device."
                }
            }
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
