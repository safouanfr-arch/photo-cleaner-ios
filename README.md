# PhotoCleaner

[![iOS build](https://github.com/safouanfr-arch/photo-cleaner-ios/actions/workflows/build.yml/badge.svg?branch=main)](https://github.com/safouanfr-arch/photo-cleaner-ios/actions/workflows/build.yml)

An iOS app that helps you review a photo library and decide which shots to keep. It groups bursts and visually similar photos, and ranks candidates using image quality cues.

## How it works

1. PhotoKit reads the assets authorized by the user.
2. Vision feature prints identify visually similar images. Core Image also supplies signals for quality scoring.
3. The review screen suggests photos to keep. The user can change those selections and confirm any deletion through the app and PhotoKit.

The analysis runs on the device. The source is organized into SwiftUI features, PhotoKit access, similarity grouping, and quality scoring.

## Open in Xcode

Open `PhotoCleaner.xcodeproj`, select the `PhotoCleaner` target, and run on an iOS 16 or newer simulator or device. Add sample photos to the simulator library to try the scan and review flow. For device signing, select a development team in Xcode and use a bundle identifier available to that team.

The GitHub Actions workflow compiles the app for the iOS Simulator.
