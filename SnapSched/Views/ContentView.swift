import SwiftUI
import PhotosUI
import VisionKit

struct ContentView: View {

    @Environment(AppState.self) private var appState
    @State private var pickerItem: PhotosPickerItem?
    @State private var showScanner = false
    @State private var showVoiceRecorder = false
    @State private var errorMessage: String?
    @State private var showError = false

    var body: some View {
        NavigationStack(path: Bindable(appState).navigationPath) {
            VStack(spacing: 32) {
                Spacer()

                Image(systemName: "calendar.badge.plus")
                    .font(.system(size: 80))
                    .foregroundStyle(.tint)
                    .symbolEffect(.bounce, value: pickerItem != nil)

                VStack(spacing: 8) {
                    Text("SnapSchedule")
                        .font(.largeTitle.bold())

                    Text("Turn any image into a calendar event.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                Spacer()

                VStack(spacing: 12) {
                    // Document scanner — best for physical flyers (auto-deskews + enhances)
                    if VNDocumentCameraViewController.isSupported {
                        Button {
                            showScanner = true
                        } label: {
                            Label("Scan Flyer", systemImage: "doc.viewfinder")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }

                    // Voice input — describe the event by speaking
                    Button {
                        showVoiceRecorder = true
                    } label: {
                        Label("Describe Event", systemImage: "mic")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    // Photo library picker — best for screenshots / saved images
                    PhotosPicker(
                        selection: $pickerItem,
                        matching: .images
                    ) {
                        Label("Choose Photo", systemImage: "photo.on.rectangle.angled")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    Text("or share an image to SnapSchedule from any app")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 40)
            }
            .navigationDestination(for: NavDestination.self) { destination in
                switch destination {
                case .processing:
                    ProcessingView(source: appState.inputSource)
                case .preview:
                    if let event = appState.extractedEvent {
                        EventPreviewView(event: event)
                    }
                }
            }
            .alert("Could Not Process Image", isPresented: $showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "An unknown error occurred.")
            }
            .onChange(of: appState.processingState.isFailed) { _, isFailed in
                if isFailed, case .failed(let error) = appState.processingState {
                    errorMessage = error.localizedDescription
                    showError = true
                }
            }
            .sheet(isPresented: $showScanner) {
                DocumentScannerView { image in
                    showScanner = false
                    Task { await appState.process(image: image) }
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showVoiceRecorder) {
                VoiceRecordingView(
                    onTranscript: { text in
                        showVoiceRecorder = false
                        Task { await appState.process(text: text) }
                    },
                    onCancel: { showVoiceRecorder = false }
                )
            }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await appState.process(image: image)
                }
                pickerItem = nil
            }
        }
    }
}

// MARK: - VNDocumentCameraViewController wrapper

struct DocumentScannerView: UIViewControllerRepresentable {

    let onImage: (UIImage) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onImage: onImage)
    }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let vc = VNDocumentCameraViewController()
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onImage: (UIImage) -> Void

        init(onImage: @escaping (UIImage) -> Void) {
            self.onImage = onImage
        }

        func documentCameraViewController(
            _ controller: VNDocumentCameraViewController,
            didFinishWith scan: VNDocumentCameraScan
        ) {
            // Use only the first page; the user can re-scan if a flyer has two sides.
            guard scan.pageCount > 0 else { return }
            onImage(scan.imageOfPage(at: 0))
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            controller.dismiss(animated: true)
        }

        func documentCameraViewController(
            _ controller: VNDocumentCameraViewController,
            didFailWithError error: Error
        ) {}
    }
}
