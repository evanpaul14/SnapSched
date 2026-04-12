import SwiftUI
import UIKit

// MARK: - Navigation destinations

enum NavDestination: Hashable {
    case processing
    case preview
}

// MARK: - Processing state

enum ProcessingState {
    case idle
    case processing
    case failed(Error)
    case done

    var isFailed: Bool {
        if case .failed = self { return true }
        return false
    }
}

// MARK: - Input source

enum InputSource {
    case image, voice
}

// MARK: - App state

@Observable
@MainActor
final class AppState {

    // Navigation
    var navigationPath = NavigationPath()

    // Pipeline state
    var processingState: ProcessingState = .idle
    var extractedEvent: ExtractedEvent?
    var inputSource: InputSource = .image

    // Services (actors — safe to hold here and await)
    let ocrService = OCRService()
    let parserService = EventParserService()
    let calendarService = CalendarService()

    // MARK: - Pipeline

    func process(image: UIImage) async {
        inputSource = .image
        processingState = .processing
        navigationPath.append(NavDestination.processing)

        do {
            let text = try await ocrService.extractText(from: image)

            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw ProcessingError.noTextFound
            }

            let event = try await parserService.parseEvent(from: text)
            extractedEvent = event
            processingState = .done
            // Replace .processing with .preview so back button returns to ContentView
            navigationPath.removeLast()
            navigationPath.append(NavDestination.preview)
        } catch {
            processingState = .failed(error)
            navigationPath = NavigationPath() // pop back to root
        }
    }

    func process(text: String) async {
        inputSource = .voice
        processingState = .processing
        navigationPath.append(NavDestination.processing)

        do {
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw ProcessingError.noTextFound
            }
            let event = try await parserService.parseEvent(from: text)
            extractedEvent = event
            processingState = .done
            navigationPath.removeLast()
            navigationPath.append(NavDestination.preview)
        } catch {
            processingState = .failed(error)
            navigationPath = NavigationPath()
        }
    }

    // MARK: - Share Extension handoff

    func handleOpenURL(_ url: URL) {
        guard url.scheme == "snapsched", url.host == "process" else { return }
        loadPendingImageFromSharedContainer()
    }

    private func loadPendingImageFromSharedContainer() {
        guard
            let container = FileManager.default
                .containerURL(forSecurityApplicationGroupIdentifier: AppGroup.identifier),
            let defaults = UserDefaults(suiteName: AppGroup.identifier),
            let payloadData = defaults.data(forKey: AppGroup.pendingImageKey),
            let payload = try? JSONDecoder().decode(PendingImagePayload.self, from: payloadData)
        else { return }

        let imageURL = container.appendingPathComponent(payload.imageFileName)
        guard
            let data = try? Data(contentsOf: imageURL),
            let image = UIImage(data: data)
        else { return }

        // Clean up shared container
        try? FileManager.default.removeItem(at: imageURL)
        defaults.removeObject(forKey: AppGroup.pendingImageKey)
        defaults.synchronize()

        Task {
            await process(image: image)
        }
    }

    // MARK: - Errors

    enum ProcessingError: LocalizedError {
        case noTextFound

        var errorDescription: String? {
            switch self {
            case .noTextFound:
                return "No text was found in this image. Please try an image with visible text."
            }
        }
    }
}
