# Atmos — Native SwiftUI Weather

A native iOS 26+ weather app built entirely with SwiftUI. The interface follows Apple's Human Interface Guidelines and uses Liquid Glass selectively for controls and supporting surfaces.

## Requirements
- Xcode 26 or later
- iOS 26.0+
- iPhone and iPad

## Open
Open `Atmos.xcodeproj` in Xcode, select the Atmos scheme, choose an iOS 26+ simulator or device, and run.

## Weather data
Forecasts and geocoding are provided by [Open-Meteo](https://open-meteo.com/) with no API key required. Current-location weather uses Core Location and asks for permission only when you tap the location control.

## Privacy
Location is used only to request weather for your current coordinates. It is not stored or sent to an account service.

## Project structure
- `AtmosApp.swift` — app entry point
- `ContentView.swift` — main weather experience and city search
- `WeatherService.swift` — Open-Meteo forecast and geocoding client
- `WeatherModels.swift` — API response models and presentation helpers
- `LocationManager.swift` — native Core Location integration
