import Foundation
import Speech
import AVFoundation
import Combine

class SpeechAnalyzerManager: ObservableObject {
    @Published var transcriptSegments: [TranscriptSegment] = []
    @Published var isRecording = false
    @Published var authorizationStatus: AuthStatus = .notDetermined
    @Published var errorMessage: String?

    private var audioEngine: AVAudioEngine?
    private var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
    private var analysisTask: Task<Void, Never>?
    private var lastFinalizationTime: CMTime = .zero

    enum AuthStatus {
        case notDetermined
        case authorized
        case denied
        case restricted
    }

    struct TranscriptSegment: Identifiable {
        let id = UUID()
        var text: String
        let timestamp: Date
        let range: CMTimeRange
        var isFinalized: Bool
    }

    init() {
        // Don't check authorization in init - do it later
    }

    @MainActor func checkAuthorization() {
        // Check speech recognition authorization
        let speechStatus = SFSpeechRecognizer.authorizationStatus()

        switch speechStatus {
        case .authorized:
            authorizationStatus = .authorized
        case .denied:
            authorizationStatus = .denied
        case .restricted:
            authorizationStatus = .restricted
        case .notDetermined:
            authorizationStatus = .notDetermined
        @unknown default:
            authorizationStatus = .notDetermined
        }
    }

    @MainActor func requestAuthorization() async {
        // Request speech recognition authorization
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            SFSpeechRecognizer.requestAuthorization { [weak self] status in
                guard let self = self else {
                    continuation.resume()
                    return
                }
                Task { @MainActor in
                    switch status {
                    case .authorized:
                        self.authorizationStatus = .authorized
                    case .denied:
                        self.authorizationStatus = .denied
                        self.errorMessage = "Speech recognition access denied"
                    case .restricted:
                        self.authorizationStatus = .restricted
                        self.errorMessage = "Speech recognition is restricted"
                    case .notDetermined:
                        self.authorizationStatus = .notDetermined
                    @unknown default:
                        self.authorizationStatus = .notDetermined
                    }
                    continuation.resume()
                }
            }
        }

        // Request microphone authorization
        let micStatus = await AVCaptureDevice.requestAccess(for: .audio)
        if !micStatus {
            errorMessage = "Microphone access denied"
        }
    }

    @MainActor func startRecording() async {
        if authorizationStatus != .authorized {
            await requestAuthorization()
            guard authorizationStatus == .authorized else {
                errorMessage = "Authorization required to start recording"
                return
            }
        }

        do {
            // Create speech transcriber module with explicit locale
            let locale = Locale(identifier: "en_US")
            let transcriber = SpeechTranscriber(
                locale: locale,
                transcriptionOptions: [],
                reportingOptions: [.volatileResults, .fastResults],
                attributeOptions: []
            )

            // Get the best audio format for the modules
            let bestFormat = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])

            guard let recordingFormat = bestFormat else {
                errorMessage = "Failed to get compatible audio format"
                isRecording = false
                return
            }

            print("Using audio format: \(recordingFormat)")

            // Create input stream for audio buffers
            let (stream, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
            self.inputContinuation = continuation

            // Create SpeechAnalyzer with the transcriber module
            let analyzer = SpeechAnalyzer(
                inputSequence: stream,
                modules: [transcriber]
            )

            // Prepare the analyzer with the audio format
            try await analyzer.prepareToAnalyze(in: recordingFormat)

            // Create audio engine
            let engine = AVAudioEngine()
            self.audioEngine = engine

            let inputNode = engine.inputNode
            let hardwareFormat = inputNode.outputFormat(forBus: 0)

            print("Hardware format: \(hardwareFormat)")

            // Clear previous transcripts and reset finalization tracking
            transcriptSegments.removeAll()
            lastFinalizationTime = .zero
            isRecording = true
            errorMessage = nil

            // Start audio engine
            try engine.start()

            // Create converter if formats don't match
            var converter: AVAudioConverter?
            if hardwareFormat != recordingFormat {
                converter = AVAudioConverter(from: hardwareFormat, to: recordingFormat)
                guard converter != nil else {
                    errorMessage = "Failed to create audio converter"
                    isRecording = false
                    engine.stop()
                    return
                }
            }

            // Track sample time for proper timestamp calculation
            var frameCounter: Int64 = 0

            // Install tap on input node to capture audio
            // Smaller buffer size = more frequent updates (256 frames ≈ 5ms at 48kHz)
            // Trade-off: smaller buffers mean more CPU overhead but faster transcription updates
            inputNode.installTap(onBus: 0, bufferSize: 768, format: hardwareFormat) { [weak self] buffer, _ in
                guard let self = self else { return }

                let outputBuffer: AVAudioPCMBuffer

                if let converter = converter {
                    // Convert to the required format
                    guard let convertedBuffer = AVAudioPCMBuffer(
                        pcmFormat: recordingFormat,
                        frameCapacity: AVAudioFrameCount(Double(buffer.frameLength) * recordingFormat.sampleRate / hardwareFormat.sampleRate) + 1
                    ) else { return }

                    var error: NSError?
                    let inputBlock: AVAudioConverterInputBlock = { _, outStatus in
                        outStatus.pointee = .haveData
                        return buffer
                    }

                    let status = converter.convert(to: convertedBuffer, error: &error, withInputFrom: inputBlock)

                    guard status != .error, error == nil else {
                        print("Conversion error: \(String(describing: error))")
                        return
                    }

                    outputBuffer = convertedBuffer
                } else {
                    outputBuffer = buffer
                }

                // Calculate timestamp based on frame counter
                let timestamp = CMTime(
                    value: frameCounter,
                    timescale: CMTimeScale(recordingFormat.sampleRate)
                )

                frameCounter += Int64(outputBuffer.frameLength)

                // Send audio buffer to analyzer
                let input = AnalyzerInput(buffer: outputBuffer, bufferStartTime: timestamp)
                self.inputContinuation?.yield(input)
            }

            // Start analysis task
            analysisTask = Task { @MainActor in
                await self.analyzeAudio(analyzer: analyzer, transcriber: transcriber)
            }

        } catch {
            errorMessage = "Failed to start recording: \(error.localizedDescription)"
            isRecording = false
        }
    }

    @MainActor func stopRecording() {
        isRecording = false

        // Stop audio engine
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil

        // Finish input stream
        inputContinuation?.finish()
        inputContinuation = nil

        // Cancel analysis task
        analysisTask?.cancel()
        analysisTask = nil
    }

    @MainActor private func analyzeAudio(analyzer: SpeechAnalyzer, transcriber: SpeechTranscriber) async {
        do {
            // Get results from the transcriber
            for try await result in transcriber.results {
                processTranscriptionResult(result)
            }
        } catch {
            errorMessage = "Transcription error: \(error.localizedDescription)"
            stopRecording()
        }
    }

    @MainActor private func processTranscriptionResult(_ result: SpeechTranscriber.Result) {
        // Get the transcribed text as AttributedString
        let attributedText = result.text
        let text = String(attributedText.characters)

        // Skip empty results
        guard !text.isEmpty else { return }

        // Check if the finalization time has changed (watermark advanced)
        let currentFinalizationTime = result.resultsFinalizationTime
        let finalizationChanged = currentFinalizationTime != lastFinalizationTime

        if finalizationChanged {
            // A segment has been finalized - mark the last segment as finalized
            if !transcriptSegments.isEmpty {
                let lastIndex = transcriptSegments.count - 1
                transcriptSegments[lastIndex].isFinalized = true
            }

            // Update the watermark
            lastFinalizationTime = currentFinalizationTime

            // Add the new volatile segment
            let segment = TranscriptSegment(
                text: text,
                timestamp: Date(),
                range: result.range,
                isFinalized: false
            )
            transcriptSegments.append(segment)
        } else {
            // Still working on the same segment - update in place
            if !transcriptSegments.isEmpty {
                let lastIndex = transcriptSegments.count - 1
                // Only update if the last segment is not yet finalized
                if !transcriptSegments[lastIndex].isFinalized {
                    transcriptSegments[lastIndex].text = text
                }
            } else {
                // First segment ever - add it
                let segment = TranscriptSegment(
                    text: text,
                    timestamp: Date(),
                    range: result.range,
                    isFinalized: false
                )
                transcriptSegments.append(segment)
            }
        }
    }
}
