# Atmos — Native SwiftUI Weather

Atmos is a native weather app for iPhone and iPad, built with SwiftUI and Apple frameworks. It follows Apple's Human Interface Guidelines and uses Liquid Glass selectively for controls and navigation.

## Requirements

- Xcode 27.2 (CI uses the Xcode 27.2 toolchain and iOS 27.2 device SDK)
- iOS 26.0 or later
- iPhone or iPad
- XcodeGen (`brew install xcodegen`)

## Build locally

1. Install XcodeGen: `brew install xcodegen`.
2. Generate the Xcode project: `xcodegen generate`.
3. Open `Atmos.xcodeproj` in Xcode.
4. Select the `Atmos` scheme and an iOS 26+ simulator or device.
5. Build and run from Xcode.

## Continuous integration and releases

GitHub Actions builds the app and its WidgetKit extension for generic iOS/iPadOS devices using the iOS 27.2 SDK. The workflow packages an unsigned `Atmos-unsigned.ipa`, uploads it as a 30-day build artifact, and creates or updates a GitHub Release using the app's marketing version (currently 1.3.0).

The IPA is intentionally unsigned. It must be signed with a valid Apple developer provisioning profile by a sideloading tool before it can be installed on a device. The workflow runs on pushes to `main`, version tags (`v*`), and manual dispatch.

## Features

- Current conditions, feels-like temperature, humidity, wind, and daily high/low
- Detailed hourly forecast and selectable 10-day forecast
- Animated precipitation radar with timeline and playback controls
- Active U.S. National Weather Service alerts, including severity and safety guidance
- City search and reorderable saved locations
- Reorderable weather detail cards with dedicated detail views
- Home Screen widgets (small, medium, and large)
- Fahrenheit/Celsius, mph/km/h, and inches/millimeters preferences
- Optional current-location weather using Core Location
- Adaptive iPhone and iPad layouts, light and dark appearance support
- Native SwiftUI navigation, controls, charts, and MapKit integration

## Data providers

- **Forecasts and geocoding:** [Open-Meteo](https://open-meteo.com/)
- **Radar frames and tiles:** [RainViewer](https://www.rainviewer.com/)
- **U.S. weather alerts:** [National Weather Service API](https://www.weather.gov/documentation/services-web-api)
- **Maps:** Apple MapKit

Weather data availability and alert coverage depend on the providers and the selected location. National Weather Service alerts are available for supported U.S. locations.

## Widgets

The widget reads the most recently viewed forecast snapshot from the shared iOS App Group container on the device. Open Atmos and load or refresh a location to update the widget. Add Atmos Weather from the iOS Home Screen widget gallery.

## Privacy

Atmos does not require an account and does not operate an app backend. Saved locations, preferences, and the latest widget forecast snapshot are stored locally on the device. Location access is optional. Weather, geocoding, radar, and map requests are made to the relevant third-party providers; those providers may process request information under their own privacy policies.

Read the full [Privacy Policy](privacy%20policy.md).

## App Store description

The plain-text App Store description is in [description.md](description.md).

## Project structure

- `Atmos/` — native SwiftUI application and weather services
- `AtmosWeatherWidget/` — native WidgetKit extension
- `Assets.xcassets/` — app assets
- `project.yml` — XcodeGen project definition
- `.github/workflows/ios-build.yml` — iOS/iPadOS device build and unsigned IPA release workflow
- `description.md` — plain-text App Store description
- `privacy policy.md` — full privacy policy
