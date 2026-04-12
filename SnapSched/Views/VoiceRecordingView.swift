import SwiftUI

struct VoiceRecordingView: View {

    /// Called with the final transcript when the user taps Done.
    let onTranscript: (String) -> Void
    /// Called when the user cancels.
    let onCancel: () -> Void

    @State private var transcript = ""
    @State private var isRecording = false
    @State private var errorMessage: String?
    @State private var pulse = false

    private let service = VoiceInputService()

    var body: some View {
        VStack(spacing: 0) {

            // ── Toolbar ──────────────────────────────────────────────
            HStack {
                Button("Cancel", role: .cancel) { cancel() }
                Spacer()
                Text("Voice Input")
                    .font(.headline)
                Spacer()
                Button("Done") { submit() }
                    .fontWeight(.semibold)
                    .disabled(transcript.isEmpty)
            }
            .padding()

            Spacer()

            // ── Mic animation ────────────────────────────────────────
            ZStack {
                if isRecording {
                    Circle()
                        .fill(.red.opacity(0.12))
                        .frame(width: 140, height: 140)
                        .scaleEffect(pulse ? 1.25 : 1.0)
                        .animation(
                            .easeInOut(duration: 0.9).repeatForever(autoreverses: true),
                            value: pulse
                        )
                }
                Circle()
                    .fill(isRecording ? Color.red : Color.secondary.opacity(0.25))
                    .frame(width: 88, height: 88)
                Image(systemName: isRecording ? "mic.fill" : "mic")
                    .font(.system(size: 36, weight: .medium))
                    .foregroundStyle(isRecording ? .white : .secondary)
            }
            .padding(.bottom, 32)

            // ── Live transcript ──────────────────────────────────────
            Group {
                if let errorMessage {
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                } else if transcript.isEmpty {
                    Text(isRecording ? "Listening…" : "Starting…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .italic()
                } else {
                    ScrollView {
                        Text(transcript)
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }
                    .frame(maxHeight: 200)
                }
            }
            .padding(.horizontal, 24)

            Spacer()

            Text("Describe your event — include date, time, and location.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .padding(.bottom, 40)
        }
        .task { await record() }
    }

    // MARK: - Recording lifecycle

    private func record() async {
        let granted = await VoiceInputService.requestPermissions()
        guard granted else {
            errorMessage = "Microphone and speech recognition access is required.\nGo to Settings to allow access."
            return
        }

        do {
            let stream = try await service.startRecording()
            isRecording = true
            pulse = true
            for try await partial in stream {
                transcript = partial
            }
            isRecording = false
            pulse = false
        } catch is CancellationError {
            // View dismissed — normal shutdown.
            isRecording = false
            pulse = false
        } catch {
            isRecording = false
            pulse = false
            if transcript.isEmpty {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func stopService() {
        Task { await service.stopRecording() }
    }

    private func submit() {
        let text = transcript
        stopService()
        onTranscript(text)
    }

    private func cancel() {
        stopService()
        onCancel()
    }
}
