import SwiftUI

public struct ContentView: View {
    @StateObject private var speechManager = SpeechAnalyzerManager()

    public init() {}

    public var body: some View {
        VStack(spacing: 20) {
            // Header
            Text("Real-time Speech Transcription")
                .font(.title)
                .padding(.top)

            // Authorization status
            if speechManager.authorizationStatus != .authorized {
                VStack {
                    Text("Authorization Status: \(statusText)")
                        .foregroundColor(.secondary)

                    Button("Request Authorization") {
                        Task {
                            await speechManager.requestAuthorization()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding()
            }

            // Error message
            if let error = speechManager.errorMessage {
                Text("Error: \(error)")
                    .foregroundColor(.red)
                    .padding()
            }

            // Start/Stop button
            Button(action: {
                if speechManager.isRecording {
                    speechManager.stopRecording()
                } else {
                    Task {
                        await speechManager.startRecording()
                    }
                }
            }) {
                HStack {
                    Image(systemName: speechManager.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                        .font(.title2)
                    Text(speechManager.isRecording ? "Stop Recording" : "Start Recording")
                }
                .frame(minWidth: 200)
            }
            .buttonStyle(.borderedProminent)
            .tint(speechManager.isRecording ? .red : .blue)
            .disabled(speechManager.authorizationStatus != .authorized)

            // Transcript display
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(speechManager.transcriptSegments) { segment in
                            HStack(alignment: .top) {
                                Text(formatTime(segment.timestamp))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .frame(width: 60, alignment: .leading)

                                Text(segment.text)
                                    .font(.system(size: 18, weight: .medium, design: .default)  )
                                    .foregroundColor(segment.isFinalized ? .primary : .blue)
                            }
                            .id(segment.id)
                            .padding(.horizontal)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: .infinity)
                .background(Color(nsColor: .textBackgroundColor))
                .cornerRadius(8)
                .padding()
                .onChange(of: speechManager.transcriptSegments.count) { _ in
                    // Auto-scroll to the latest segment
                    if let lastSegment = speechManager.transcriptSegments.last {
                        withAnimation {
                            proxy.scrollTo(lastSegment.id, anchor: .bottom)
                        }
                    }
                }
            }

            Spacer()
        }
        .frame(minWidth: 600, minHeight: 400)
        .padding()
        .onAppear {
            speechManager.checkAuthorization()
        }
    }

    private var statusText: String {
        switch speechManager.authorizationStatus {
        case .notDetermined:
            return "Not Determined"
        case .authorized:
            return "Authorized"
        case .denied:
            return "Denied"
        case .restricted:
            return "Restricted"
        }
    }

    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .medium
        return formatter.string(from: date)
    }
}


struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
