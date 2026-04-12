import Foundation

// MARK: - App Group constants (compiled into both main app and Share Extension)

enum AppGroup {
    static let identifier = "group.com.snapsched.shared"
    static let pendingImageKey = "pendingImagePayload"
}

// MARK: - Share Extension → Main App handoff

struct PendingImagePayload: Codable {
    /// File name (not full path) of the JPEG written to the shared container.
    let imageFileName: String
    let receivedAt: Date
}

// MARK: - Extracted event model

struct ExtractedEvent: Codable, Identifiable {
    var id: UUID = UUID()
    var title: String
    var startDate: Date?
    var endDate: Date?
    /// Display text shown in the location field ("Place Name\nStreet, City, State ZIP, Country").
    var location: String?
    /// Coordinates for EKStructuredLocation — stored as plain Doubles because
    /// CLLocationCoordinate2D is not Codable.
    var locationLatitude: Double?
    var locationLongitude: Double?
    var notes: String?
    /// "daily", "weekly", "monthly", or "yearly" if the event repeats; nil otherwise.
    var recurrenceFrequency: String?
    /// The raw OCR text used to derive this event; kept for display and re-parsing.
    var rawOCRText: String
}
