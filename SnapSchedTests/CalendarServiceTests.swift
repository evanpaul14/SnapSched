import Testing
import EventKit
import Foundation
@testable import SnapSched

struct CalendarServiceTests {

    @Test func makeEventMapsFieldsCorrectly() async {
        let service = CalendarService()
        let start = Date()
        let end = start.addingTimeInterval(3600)

        let extracted = ExtractedEvent(
            title: "Team Standup",
            startDate: start,
            endDate: end,
            location: "Conference Room A",
            notes: "Weekly sync",
            rawOCRText: "Team Standup"
        )

        let ekEvent = await service.makeEvent(from: extracted)
        #expect(ekEvent.title == "Team Standup")
        #expect(ekEvent.location == "Conference Room A")
        #expect(ekEvent.notes == "Weekly sync")
        #expect(abs(ekEvent.startDate.timeIntervalSince(start)) < 1)
        #expect(abs(ekEvent.endDate.timeIntervalSince(end)) < 1)
    }

    @Test func makeEventUsesDefaultEndWhenNil() async {
        let service = CalendarService()
        let start = Date()

        let extracted = ExtractedEvent(
            title: "Event",
            startDate: start,
            endDate: nil,
            location: nil,
            notes: nil,
            rawOCRText: ""
        )

        let ekEvent = await service.makeEvent(from: extracted)
        // Default end should be 1 hour after start
        let expectedEnd = start.addingTimeInterval(3600)
        #expect(abs(ekEvent.endDate.timeIntervalSince(expectedEnd)) < 1)
    }
}
