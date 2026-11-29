# Atmos — Native SwiftUI Weather

Atmos is a native iPhone and iPad weather app built with SwiftUI and Apple frameworks. It follows Apple's Human Interface Guidelines and uses Liquid Glass selectively for controls and navigation.

## Requirements
- Xcode 27 (CI uses Xcode 27.2 and the iOS/iPadOS 27.2 SDK)
- iOS 26.0 or later
- iPhone and iPad
- XcodeGen (brew install xcodegen)

## Build
1. Install XcodeGen: brew install xcodegen
2. Generate the project: xcodegen generate
3. Open Atmos.xcodeproj in Xcode.
4. Select the Atmos scheme and an iOS 26+ simulator or device.

GitHub Actions builds the app and WidgetKit extension against both the iOS 27.2 device SDK and iOS 27.2 Simulator SDK, then builds on iPhone and iPad simulators. Pushing a version tag such as `v1.0.0` also packages an unsigned `Atmos-unsigned.ipa` and attaches it to the matching GitHub Release. The IPA is not signed and must be signed with a valid Apple developer provisioning profile by a sideloading tool before installation.

## Features
- Current conditions, hourly forecast, and 7-day forecast
- Saved cities and multi-city weather list
- MapKit map with RainViewer radar tile overlay
- Active US National Weather Service alerts for supported US locations
- Fahrenheit/Celsius, mph/km/h, and inches/millimeters preferences
- Home Screen widgets (small, medium, and large)
- Adaptive iPhone and iPad layouts
- Optional current-location weather with Core Location

## Data providers
- Forecasts and geocoding: Open-Meteo
- Radar tiles: RainViewer
- US weather alerts: National Weather Service API
- Maps: Apple MapKit

## Widgets
The widget reads the most recently viewed forecast from the shared App Group container. Open Atmos and refresh a location to update the widget. Add Atmos Weather from the iOS Home Screen widget gallery.

## Privacy
Atmos does not require an account. Saved locations and preferences stay on device. Location is requested only after tapping the location control. Weather requests send coordinates to the selected weather provider.

## Project structure
- Atmos/ — native SwiftUI application
- AtmosWeatherWidget/ — native WidgetKit extension
- project.yml — XcodeGen project definition
- .github/workflows/ios-build.yml — iOS/iPadOS 27 simulator builds
