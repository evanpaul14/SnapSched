import Speech
import AVFoundation

actor VoiceInputService {

    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    // MARK: - Permissions

    static func requestPermissions() async -> Bool {
        let speechGranted = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
        guard speechGranted else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    // MARK: - Recording

    /// Starts the microphone and returns a stream of live partial transcripts.
    /// Call `stopRecording()` to end the session.
    func startRecording() throws -> AsyncThrowingStream<String, Error> {
        stopRecording() // clean up any stale session

        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
            throw VoiceError.recognizerUnavailable
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        try AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement,
                                                         options: .duckOthers)
        try AVAudioSession.sharedInstance().setActive(true,
                                                       options: .notifyOthersOnDeactivation)

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        let (stream, continuation) = AsyncThrowingStream.makeStream(of: String.self,
                                                                     throwing: Error.self)

        // @unchecked Sendable box so the request can be captured in the @Sendable tap block.
        final class RequestBox: @unchecked Sendable {
            let value: SFSpeechAudioBufferRecognitionRequest
            init(_ v: SFSpeechAudioBufferRecognitionRequest) { value = v }
        }
        let box = RequestBox(request)

        let task = recognizer.recognitionTask(with: request) { result, error in
            if let result {
                continuation.yield(result.bestTranscription.formattedString)
                if result.isFinal { continuation.finish() }
            }
            if let error { continuation.finish(throwing: error) }
        }

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            box.value.append(buffer)
        }

        engine.prepare()
        try engine.start()

        self.audioEngine = engine
        self.recognitionRequest = request
        self.recognitionTask = task

        return stream
    }

    func stopRecording() {
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)

        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil

        try? AVAudioSession.sharedInstance().setActive(false,
                                                        options: .notifyOthersOnDeactivation)
    }

    // MARK: - Errors

    enum VoiceError: LocalizedError {
        case recognizerUnavailable

        var errorDescription: String? {
            "Speech recognition is not available on this device."
        }
    }
}
