import ProjectDescription

let project = Project(
    name: "SwiftCaptionTesting",
    targets: [
        .target(
            name: "SwiftCaptionTesting",
            destinations: .macOS,
            product: .app,
            bundleId: "dev.tuist.SwiftCaptionTesting",
            infoPlist: .extendingDefault(with: [
                "NSMicrophoneUsageDescription": "This app needs access to the microphone to provide real-time speech transcription.",
                "NSSpeechRecognitionUsageDescription": "This app uses speech recognition to transcribe audio in real-time.",
            ]),
            buildableFolders: [
                "SwiftCaptionTesting/Sources",
                "SwiftCaptionTesting/Resources",
            ],
            dependencies: []
        ),
        .target(
            name: "SwiftCaptionTestingTests",
            destinations: .macOS,
            product: .unitTests,
            bundleId: "dev.tuist.SwiftCaptionTestingTests",
            infoPlist: .default,
            buildableFolders: [
                "SwiftCaptionTesting/Tests"
            ],
            dependencies: [.target(name: "SwiftCaptionTesting")]
        ),
    ]
)
