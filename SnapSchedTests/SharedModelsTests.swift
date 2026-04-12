import Testing
import Foundation
@testable import SnapSched

struct SharedModelsTests {

    @Test func pendingImagePayloadRoundTrip() throws {
        let payload = PendingImagePayload(imageFileName: "test_abc.jpg", receivedAt: Date())
        let data = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(PendingImagePayload.self, from: data)
        #expect(decoded.imageFileName == payload.imageFileName)
    }

    @Test func extractedEventRoundTrip() throws {
        var event = ExtractedEvent(
            title: "Summer Concert",
            startDate: Date(),
            endDate: Date().addingTimeInterval(7200),
            location: "The Ryman",
            notes: "Bring ticket",
            rawOCRText: "Summer Concert\nThe Ryman\nSaturday 7pm"
        )
        event.id = UUID()
        let data = try JSONEncoder().encode(event)
        let decoded = try JSONDecoder().decode(ExtractedEvent.self, from: data)
        #expect(decoded.title == event.title)
        #expect(decoded.location == event.location)
        #expect(decoded.notes == event.notes)
    }

    @Test func appGroupIdentifierNonEmpty() {
        #expect(!AppGroup.identifier.isEmpty)
        #expect(AppGroup.identifier.hasPrefix("group."))
    }
}
