# Privacy Policy

**Effective date:** November 29, 2026

Atmos is a weather application for iPhone and iPad. This policy explains what information the app uses, how it is handled, and which services receive requests when you use weather features.

## Summary

- Atmos does not require an account.
- Atmos does not operate a user-data server.
- The app does not include advertising, analytics, or cross-app tracking SDKs.
- Saved locations, display preferences, and widget forecast data are stored locally on your device and in the app's shared iOS app-group container.
- Location access is optional and is requested only when you choose to use your current location.

## Information used by Atmos

### Location

If you choose **Use current location**, Atmos requests access to your device's location while the app is in use. The app uses the resulting coordinates to request a forecast and, for supported U.S. locations, active weather alerts. Location access is not required: you can search for a city instead.

Atmos does not operate a location database or send location information to an Atmos-operated server. Coordinates are included in requests to the relevant weather services so they can return conditions and alerts for that area.

### City searches and selected locations

When you search for a place, the search text is sent to the Open-Meteo geocoding service to find matching locations. When you select a place, its name and coordinates can be saved on your device so it appears in your saved locations list.

### Weather and radar requests

To provide the app's features, Atmos sends the relevant place coordinates or map-tile requests to these services:

- **Open-Meteo** — city geocoding and weather forecasts.
- **RainViewer** — precipitation radar frames and map tiles.
- **National Weather Service (United States)** — active weather alerts for supported U.S. coordinates.
- **Apple MapKit** — map display and map-related services provided by Apple.

These services receive the network information needed to respond to requests. Depending on each provider's systems and policies, that may include your IP address, request details, and the coordinates or map area requested. Their handling of information is governed by their own privacy policies and terms, not this policy.

## Information stored on your device

Atmos stores app settings and data locally using iOS app storage. This can include:

- Saved city names and coordinates.
- Temperature, wind-speed, and precipitation-unit preferences.
- Your chosen order for weather detail cards.
- The most recently viewed forecast snapshot and its update time, for display in the app and its Home Screen widget.

The app and its widget share the latest forecast snapshot through an iOS App Group container. This shared data remains on your device. You can remove saved locations in the app, reset preferences where available, or remove locally stored app data by deleting the app. iOS may manage widget and app-group data as part of app removal.

## Sharing and disclosure

Atmos does not sell personal information. The app does not provide personal information to advertisers and does not include advertising or cross-app tracking.

Information is sent to the service providers listed above only as needed to provide the feature you use. Those providers process requests under their own privacy practices. Atmos does not control their independent collection, retention, or use of request data.

## Data retention and security

Atmos does not maintain an account or a server-side profile for you. App preferences, saved locations, and the widget snapshot are retained locally until you change or delete them, or remove the app and its associated data. Network requests are transmitted using HTTPS where supported by the service endpoints.

No method of electronic storage or internet transmission can be guaranteed to be completely secure.

## Children's privacy

Atmos is a general-purpose weather app and does not knowingly collect personal information from children. The app has no account registration or advertising features.

## Your choices

- You can deny or revoke location permission at any time in iOS Settings. City search remains available without location permission.
- You can remove saved places from the app.
- You can change weather units and other preferences in Settings.
- You can stop using the widget by removing it from your Home Screen.

## Changes to this policy

This policy may be updated when the app's features, data practices, or service providers change. The effective date at the top of this document indicates when it was most recently revised. Material changes will be reflected in an updated version of this file.

## Contact

For questions about this policy or Atmos's privacy practices, please open an issue in the [Atmos GitHub repository](https://github.com/tling0001/swiftui-weather-app/issues).
