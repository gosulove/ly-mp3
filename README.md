# LocalPlayer

A native iOS local audio player built with SwiftUI, AVFoundation, and MediaPlayer.

## Features

- **Auto-Synced Files App Folder**: Exposes `On My iPhone > LocalPlayer` in the iOS Files app (`UIFileSharingEnabled` & `LSSupportsOpeningDocumentsInPlace`). Automatically rescans on launch, foreground return, and pull-to-refresh.
- **Multi-Format Audio & Metadata**: Supports `.mp3`, `.m4a`, `.wav`, `.aac`, and `.flac`. Extracts embedded Title, Artist, Album, Artwork, and exact duration via `AVURLAsset`.
- **Multi-Select Import**: Tap `+` in the navigation bar to import multiple audio files directly into the app's `Documents` directory.
- **Library Controls**: Real-time search by title or artist, `All Tracks` / `Recently Added` sorting, swipe-to-delete (removes local file), and animated waveform indicator on the active track.
- **Mini Player & Full-Screen Now Playing**: Floating frosted-glass mini player and full-screen Now Playing screen with scrubber, Shuffle, Repeat One, and AirPlay route picker.
- **System Media Integration**: Background audio playback (`AVAudioSession` `.playback`), Lock Screen, Control Center, and Dynamic Island controls via `MPNowPlayingInfoCenter` and `MPRemoteCommandCenter`.

## Project Configuration

- **Bundle ID**: `com.leongyutrading.lymp3`
- **Deployment Target**: iOS 17.0 (iPhone, Portrait only)
- **Project Generator**: [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`project.yml`)

## Local Setup

```bash
brew install xcodegen
xcodegen generate
open LocalPlayer.xcodeproj
```

## CI/CD (TestFlight)

Pushing to `main` (or manually triggering `.github/workflows/testflight.yml`) automatically generates the Xcode project, archives, signs with the App Store Connect API Key, exports an `.ipa`, and uploads it to TestFlight using repository secrets:

- `APPLE_TEAM_ID`
- `ASC_ISSUER_ID`
- `ASC_KEY_ID`
- `ASC_KEY_P8`
