import UIKit
import UniformTypeIdentifiers

/// Thin Share Extension — receives one image, saves it to the shared App Group
/// container, then immediately opens the main SnapSchedule app for processing.
/// No OCR or LLM work is done here; that all runs in the main app.
final class ShareViewController: UIViewController {

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        Task { await handleSharedImage() }
    }

    // MARK: - Image handling

    private func handleSharedImage() async {
        guard
            let extensionItem = extensionContext?.inputItems.first as? NSExtensionItem,
            let provider = extensionItem.attachments?.first(where: {
                $0.hasItemConformingToTypeIdentifier(UTType.image.identifier)
            })
        else {
            extensionContext?.cancelRequest(withError: ShareError.noImage)
            return
        }

        do {
            // Load the image from the item provider
            let image: UIImage = try await withCheckedThrowingContinuation { continuation in
                provider.loadObject(ofClass: UIImage.self) { object, error in
                    if let image = object as? UIImage {
                        continuation.resume(returning: image)
                    } else {
                        continuation.resume(throwing: error ?? ShareError.loadFailed)
                    }
                }
            }

            // Write JPEG to the shared container
            guard let container = FileManager.default
                .containerURL(forSecurityApplicationGroupIdentifier: AppGroup.identifier)
            else { throw ShareError.noContainer }

            guard let jpegData = image.jpegData(compressionQuality: 0.92) else {
                throw ShareError.encodingFailed
            }

            let fileName = "pending_\(UUID().uuidString).jpg"
            let fileURL = container.appendingPathComponent(fileName)
            try jpegData.write(to: fileURL)

            // Store the payload pointer in shared UserDefaults
            let payload = PendingImagePayload(imageFileName: fileName, receivedAt: Date())
            let payloadData = try JSONEncoder().encode(payload)
            let defaults = UserDefaults(suiteName: AppGroup.identifier)
            defaults?.set(payloadData, forKey: AppGroup.pendingImageKey)
            defaults?.synchronize()

            // Open the main app via custom URL scheme.
            // Share Extensions cannot call UIApplication.shared.open directly,
            // so we walk the responder chain to find UIApplication.
            openMainApp()

            extensionContext?.completeRequest(returningItems: [], completionHandler: nil)

        } catch {
            extensionContext?.cancelRequest(withError: error)
        }
    }

    // MARK: - URL scheme open (responder chain trick)

    private func openMainApp() {
        guard let url = URL(string: "snapsched://process") else { return }
        var responder: UIResponder? = self
        while let r = responder {
            if let application = r as? UIApplication {
                application.open(url, options: [:], completionHandler: nil)
                return
            }
            responder = r.next
        }
    }

    // MARK: - Errors

    enum ShareError: LocalizedError {
        case noImage, loadFailed, noContainer, encodingFailed

        var errorDescription: String? {
            switch self {
            case .noImage:        return "No image was provided."
            case .loadFailed:     return "Failed to load the image."
            case .noContainer:    return "App Group container is unavailable."
            case .encodingFailed: return "Failed to encode the image."
            }
        }
    }
}
