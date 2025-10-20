# SwiftCaptionTesting

A proof-of-concept macOS application for real-time speech transcription using the new Speech Analysis framework.

## ⚠️ Important Notes

**This is a proof-of-concept application, NOT intended for production use.**

## Known Issues

- [ ] Speech assets are not automatically downloaded when not present. Enabling Apple's Live Captions should acquire them, in the meantime. [Details](https://developer.apple.com/documentation/speech/assetinventory)
- [ ] There's some duplication of finalized (black) vs volatile (blue) transcript segments. I haven't worked out if this is a bug in my code, or a quirk of the speech analyzer service. You may see the volatile results duplicating the most recent finalized result briefly, particularly toward the end of a sentence segment.
- [ ] This application is _nearly_ (but not quite) as accurate as Apple's built in live transcription. The differences are very small and I think most of them stem from tweaks/minor differences in how Apple is buffering the audio vs how this application does it.
- [ ] It's not an issue with _this application_ specifically, but there are known macOS Tahoe audio loss bugs which related to audio routing and virtual devices. Rogue Amoeba has [a good writeup of the problem](https://rogueamoeba.com/support/knowledgebase/?showArticle=Troubleshooting-MacOS-26-Tahoe&product=Loopback) on their support site.

## Why does this exist?

It solves a [specific problem that I have](https://davidedmiston.com/post/2024/apple-captions-revisited/#:~:text=day%2C%20blissfully%20unencumbered.-,The%20(legally%3F)%20ugly,-Still%20with%20me), which is that Apple's own Live Captioning forcibly blanks itself out when the system audio or screen are being shared. This is immensely frustrating if you're on a video call and trying to show someone something on your screen.

## Requirements

- **macOS 26 Tahoe or newer**
- **Apple Silicon** (M1 or newer - exact minimum requirements TBD)
- **Xcode** with Swift 6+ support
- **Tuist** (for project generation)

## System Audio Setup

To transcribe system audio (rather than microphone input), you need to route system audio to a virtual microphone input. Two options:

### Option 1: macOS Audio MIDI Setup (Free)
1. Open **Audio MIDI Setup** (in `/Applications/Utilities/`)
2. Create a Multi-Output Device that includes your desired audio output
3. Create an Aggregate Device that combines your system audio with a virtual input
4. Select this aggregate device as your input in the app

### Option 2: Loopback by Rogue Amoeba (Recommended)
Use [Loopback](https://rogueamoeba.com/loopback/) to create a virtual audio device that routes system audio to a microphone input. This is significantly easier to configure than the built-in Audio MIDI Setup approach.

## Building & Running

This project uses [Tuist](https://tuist.io/) for project management.

```bash
# Generate the Xcode project
tuist generate

# Open in Xcode
open SwiftCaptionTesting.xcworkspace

# Build and run (⌘R)
```

Alternatively, build from the command line:
```bash
tuist build
```

## Permissions

On first launch, the app will request permissions for:
- **Microphone Access** - Required for audio input
- **Speech Recognition** - Required for transcription

Grant both permissions when prompted.

## Features

- Real-time speech transcription using the Speech Analysis framework
- Timestamped transcript segments
- Visual indication of finalized vs. in-progress transcriptions
- Auto-scrolling transcript view
- Simple start/stop controls

## Project Structure

```
SwiftCaptionTesting/
├── SwiftCaptionTesting/
│   └── Sources/
│       ├── SwiftCaptionTestingApp.swift    # App entry point
│       ├── ContentView.swift               # Main UI
│       └── SpeechAnalyzerManager.swift     # Speech recognition manager
└── Project.swift                           # Tuist project definition
```

## Known Limitations

- Requires macOS 26 Tahoe or newer (uses new Speech Analysis APIs)
- System audio transcription requires manual audio routing setup
- Minimum Apple Silicon requirements not yet confirmed
- Not optimized for production use

## License

MIT license
