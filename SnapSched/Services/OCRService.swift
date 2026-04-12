import Vision
import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

actor OCRService {

    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    // MARK: - Public API

    /// Extracts all text from the given image using Vision's on-device OCR.
    /// Upscales small images before recognition; leaves large images untouched.
    /// Perspective correction is intentionally omitted here — VNDocumentCameraViewController
    /// handles it before the image arrives, and running it on flat flyers/screenshots
    /// causes warping that degrades OCR quality.
    func extractText(from image: UIImage) async throws -> String {
        guard let cgImage = image.cgImage else {
            throw OCRError.invalidImage
        }

        // Upscale only if needed; returns nil (no-op) for already-large images.
        let prepared = preprocessed(cgImage) ?? cgImage

        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let observations = request.results as? [VNRecognizedTextObservation] ?? []
                let text = observations
                    .compactMap { $0.topCandidates(1).first?.string }
                    .joined(separator: "\n")
                continuation.resume(returning: text)
            }

            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true
            // Explicitly request the latest available revision for best accuracy.
            request.revision = VNRecognizeTextRequestRevision3

            let handler = VNImageRequestHandler(cgImage: prepared, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    // MARK: - Image preprocessing

    /// Upscales small images so Vision has enough pixels to work with.
    /// Deliberately keeps the image in full colour — Vision's model is trained
    /// on colour images and extracts more signal from them than from grayscale.
    /// Sharpening is only applied after an upscale to compensate for the
    /// interpolation blur; applying it unconditionally hurts sharp originals.
    private func preprocessed(_ cgImage: CGImage) -> CGImage? {
        var ciImage = CIImage(cgImage: cgImage)

        let shortSide = min(ciImage.extent.width, ciImage.extent.height)
        guard shortSide < 1_500 else { return nil } // already large enough — no-op

        let scale = 1_500.0 / shortSide
        ciImage = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))

        // Light sharpening to recover edge detail lost during upscaling.
        ciImage = ciImage.applyingFilter("CIUnsharpMask", parameters: [
            kCIInputRadiusKey:    1.5,
            kCIInputIntensityKey: 0.4,
        ])

        return ciContext.createCGImage(ciImage, from: ciImage.extent)
    }

    // MARK: - Errors

    enum OCRError: LocalizedError {
        case invalidImage

        var errorDescription: String? {
            switch self {
            case .invalidImage:
                return "The selected image could not be read. Please try a different image."
            }
        }
    }
}
