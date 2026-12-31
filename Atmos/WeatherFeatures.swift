import Foundation
import MapKit
import SwiftUI

struct WeatherConditionSymbolStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let weatherCode: Int

    // A shared tonal family, with subtle condition-specific cloud hues.
    private var cloudColor: Color {
        let light: Color
        let dark: Color
        switch weatherCode {
        case 45, 48:
            light = Color(red: 0.70, green: 0.75, blue: 0.80)
            dark = Color(red: 0.79, green: 0.84, blue: 0.89)
        case 51...67, 80...82:
            light = Color(red: 0.54, green: 0.63, blue: 0.72)
            dark = Color(red: 0.67, green: 0.76, blue: 0.85)
        case 71...77, 85...86:
            light = Color(red: 0.72, green: 0.77, blue: 0.82)
            dark = Color(red: 0.83, green: 0.87, blue: 0.91)
        case 95...99:
            light = Color(red: 0.48, green: 0.56, blue: 0.68)
            dark = Color(red: 0.62, green: 0.70, blue: 0.82)
        default:
            light = Color(red: 0.61, green: 0.66, blue: 0.72)
            dark = Color(red: 0.72, green: 0.77, blue: 0.83)
        }
        return colorScheme == .light ? light : dark
    }

    private var precipitationColor: Color {
        colorScheme == .light
            ? Color(red: 0.20, green: 0.55, blue: 0.86)
            : Color(red: 0.40, green: 0.70, blue: 0.98)
    }

    func body(content: Content) -> some View {
        switch weatherCode {
        case 0, 1:
            content
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(.yellow)
        case 2:
            content
                .symbolRenderingMode(.palette)
                .foregroundStyle(.yellow, cloudColor)
        case 51...67, 71...82, 85...86, 95...99:
            content
                .symbolRenderingMode(.palette)
                .foregroundStyle(cloudColor, precipitationColor, .yellow)
        default:
            content
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(cloudColor)
        }
    }
}

enum TemperatureUnit: String, CaseIterable, Identifiable {
    case fahrenheit, celsius
    var id: String { rawValue }
    var title: String { self == .fahrenheit ? "Fahrenheit" : "Celsius" }
    var symbol: String { self == .fahrenheit ? "°F" : "°C" }
    var apiValue: String { self == .fahrenheit ? "fahrenheit" : "celsius" }
}
enum WindUnit: String, CaseIterable, Identifiable {
    case mph, kmh
    var id: String { rawValue }
    var title: String { self == .mph ? "Miles per hour" : "Kilometers per hour" }
    var apiValue: String { self == .mph ? "mph" : "kmh" }
}
enum PrecipitationUnit: String, CaseIterable, Identifiable {
    case inch, millimeter
    var id: String { rawValue }
    var title: String { self == .inch ? "Inches" : "Millimeters" }
    var apiValue: String { self == .inch ? "inch" : "mm" }
    func formattedAmount(_ value: Double) -> String {
        self == .inch ? String(format: "%.2f in", value) : String(format: "%.1f mm", value)
    }
}
struct SavedWeatherPlace: Codable, Identifiable, Hashable {
    var id: String { "\(latitude),\(longitude)" }
    let name: String
    let country: String
    let latitude: Double
    let longitude: Double
    init(name: String, country: String, latitude: Double, longitude: Double) {
        self.name = name; self.country = country; self.latitude = latitude; self.longitude = longitude
    }
    init(_ place: GeocodingResult) {
        self.init(name: place.name, country: place.country ?? "", latitude: place.latitude, longitude: place.longitude)
    }
    var title: String { country.isEmpty ? name : "\(name), \(country)" }
}
struct WeatherAlert: Decodable, Identifiable {
    let id: String
    let event: String
    let headline: String?
    let description: String?
    let instruction: String?
    let severity: String?
    let urgency: String?
    let effective: String?
    let expires: String?
    enum CodingKeys: String, CodingKey { case id, properties }
    enum PropertyKeys: String, CodingKey { case event, headline, description, instruction, severity, urgency, effective, expires }
    init(from decoder: Decoder) throws {
        let root = try decoder.container(keyedBy: CodingKeys.self)
        id = try root.decode(String.self, forKey: .id)
        let values = try root.nestedContainer(keyedBy: PropertyKeys.self, forKey: .properties)
        event = try values.decodeIfPresent(String.self, forKey: .event) ?? "Weather alert"
        headline = try values.decodeIfPresent(String.self, forKey: .headline)
        description = try values.decodeIfPresent(String.self, forKey: .description)
        instruction = try values.decodeIfPresent(String.self, forKey: .instruction)
        severity = try values.decodeIfPresent(String.self, forKey: .severity)
        urgency = try values.decodeIfPresent(String.self, forKey: .urgency)
        effective = try values.decodeIfPresent(String.self, forKey: .effective)
        expires = try values.decodeIfPresent(String.self, forKey: .expires)
    }
}
struct WeatherAlertResponse: Decodable { let features: [WeatherAlert] }
struct WidgetWeatherSnapshot: Codable {
    let place: String
    let temperature: Int
    let high: Int
    let low: Int
    let condition: String
    let symbol: String
    let updatedAt: Date
    let forecast: WeatherSnapshot?
    init(_ weather: WeatherSnapshot) {
        place = weather.locationTitle
        temperature = Int(weather.current.temperature.rounded())
        high = Int(weather.current.high.rounded())
        low = Int(weather.current.low.rounded())
        condition = WeatherSymbol.description(for: weather.current.weatherCode)
        symbol = WeatherSymbol.symbol(for: weather.current.weatherCode, isDay: weather.current.isDay)
        updatedAt = .now
        forecast = weather
    }
}
enum WidgetWeatherCache {
    static let appGroup = "group.com.tling0001.Atmos"
    static let key = "latest-weather-snapshot"
    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: appGroup) ?? .standard
    }
    static func save(_ weather: WeatherSnapshot) {
        guard let data = try? JSONEncoder().encode(WidgetWeatherSnapshot(weather)) else { return }
        defaults?.set(data, forKey: key)
    }
    static func load() -> WidgetWeatherSnapshot? {
        guard let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetWeatherSnapshot.self, from: data)
    }
    static func loadForecast() -> WeatherSnapshot? {
        load()?.forecast
    }
}
struct WeatherAlertsService {
    func activeAlerts(latitude: Double, longitude: Double) async throws -> [WeatherAlert] {
        var components = URLComponents(string: "https://api.weather.gov/alerts/active")!
        components.queryItems = [URLQueryItem(name: "point", value: "\(latitude),\(longitude)")]
        guard let url = components.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        // NWS requires a descriptive User-Agent and GeoJSON Accept header.
        request.setValue("AtmosWeather/1.3.1 (https://github.com/tling0001/swiftui-weather-app)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/geo+json", forHTTPHeaderField: "Accept")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        request.setValue("no-cache", forHTTPHeaderField: "Pragma")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard http.statusCode == 200 else {
            throw NSError(domain: "WeatherAlertsService", code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "The National Weather Service returned HTTP \(http.statusCode)."])
        }
        let alerts = try JSONDecoder().decode(WeatherAlertResponse.self, from: data).features
        return alerts.sorted {
            let left = priority($0)
            let right = priority($1)
            if left != right { return left > right }
            return ($0.effective ?? "") > ($1.effective ?? "")
        }
    }

    private func priority(_ alert: WeatherAlert) -> Int {
        let severity: Int
        switch alert.severity?.lowercased() {
        case "extreme": severity = 400
        case "severe": severity = 300
        case "moderate": severity = 200
        case "minor": severity = 100
        default: severity = 0
        }
        let urgency: Int
        switch alert.urgency?.lowercased() {
        case "immediate": urgency = 30
        case "expected": urgency = 20
        case "future": urgency = 10
        default: urgency = 0
        }
        return severity + urgency
    }
}
struct RadarFrame: Identifiable, Sendable {
    let time: Int
    let path: String
    var id: Int { time }
    var date: Date { Date(timeIntervalSince1970: TimeInterval(time)) }
}

struct RadarFrameCatalog: Sendable {
    let host: String
    let frames: [RadarFrame]

    func hourlyFrames(around now: Date) -> [RadarFrame] {
        let nowTime = now.timeIntervalSince1970
        let available = frames
            .filter { abs(Double($0.time) - nowTime) <= 6 * 60 * 60 }
            .sorted { $0.time < $1.time }
        var selected: [RadarFrame] = []
        var selectedTimes = Set<Int>()

        for hourOffset in -6...6 {
            let targetTime = nowTime + Double(hourOffset * 60 * 60)
            let candidate: RadarFrame?
            if hourOffset == 0 {
                let unselected = available.filter { !selectedTimes.contains($0.time) }
                candidate = unselected.last { Double($0.time) <= nowTime }
                    ?? unselected.min { abs(Double($0.time) - targetTime) < abs(Double($1.time) - targetTime) }
            } else {
                candidate = available
                    .filter { !selectedTimes.contains($0.time) }
                    .min { abs(Double($0.time) - targetTime) < abs(Double($1.time) - targetTime) }
            }

            guard let candidate,
                  !selectedTimes.contains(candidate.time),
                  abs(Double(candidate.time) - targetTime) <= 35 * 60 else { continue }
            selected.append(candidate)
            selectedTimes.insert(candidate.time)
        }

        return selected.sorted { $0.time < $1.time }
    }

    static func fetch() async throws -> RadarFrameCatalog {
        let url = URL(string: "https://api.rainviewer.com/public/weather-maps.json")!
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let radar = root["radar"] as? [String: Any] else {
            throw URLError(.badServerResponse)
        }
        let host = root["host"] as? String ?? "https://tilecache.rainviewer.com"
        let past = radar["past"] as? [[String: Any]] ?? []
        let nowcast = radar["nowcast"] as? [[String: Any]] ?? []
        let frames = (past + nowcast).compactMap { item -> RadarFrame? in
            guard let time = item["time"] as? Int, let path = item["path"] as? String else { return nil }
            return RadarFrame(time: time, path: path)
        }
        guard !frames.isEmpty else { throw URLError(.zeroByteResource) }
        return RadarFrameCatalog(host: host, frames: frames)
    }
}

struct RainRadarMap: View {
    let coordinate: CLLocationCoordinate2D
    var framePath: String? = nil
    var radarHost: String = "https://tilecache.rainviewer.com"
    var onTap: (() -> Void)? = nil
    var body: some View {
        RainRadarMapRepresentable(coordinate: coordinate, framePath: framePath, radarHost: radarHost, onTap: onTap)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(alignment: .topLeading) {
                Label("Radar", systemImage: "dot.radiowaves.left.and.right")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .glassEffect(.clear, in: Capsule()).padding(14)
            }
            .overlay(alignment: .bottomLeading) {
                Text("RainViewer radar · Map data © Apple")
                    .font(.caption2).padding(9)
                    .glassEffect(.clear, in: Capsule()).padding(10)
            }
    }
}

private struct RainRadarMapRepresentable: UIViewRepresentable {
    let coordinate: CLLocationCoordinate2D
    let framePath: String?
    let radarHost: String
    let onTap: (() -> Void)?

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        if onTap != nil {
            let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleMapTap))
            tap.cancelsTouchesInView = false
            tap.delegate = context.coordinator
            map.addGestureRecognizer(tap)
            context.coordinator.onTap = onTap
        }
        map.showsCompass = true
        map.showsScale = true
        map.pointOfInterestFilter = .excludingAll
        map.setRegion(MKCoordinateRegion(center: coordinate, latitudinalMeters: 520_000, longitudinalMeters: 520_000), animated: false)
        context.coordinator.updateLocation(coordinate, on: map)
        context.coordinator.updateFrame(path: framePath, host: radarHost, on: map)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.updateLocation(coordinate, on: map)
        if abs(map.centerCoordinate.latitude - coordinate.latitude) > 0.01 || abs(map.centerCoordinate.longitude - coordinate.longitude) > 0.01 {
            map.setRegion(MKCoordinateRegion(center: coordinate, latitudinalMeters: 520_000, longitudinalMeters: 520_000), animated: true)
        }
        context.coordinator.updateFrame(path: framePath, host: radarHost, on: map)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        var onTap: (() -> Void)?
        @objc func handleMapTap() { onTap?() }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }

        private var overlay: MKTileOverlay?
        private var currentTemplate: String?
        private var locationAnnotation: MKPointAnnotation?

        func updateLocation(_ coordinate: CLLocationCoordinate2D, on map: MKMapView) {
            if let locationAnnotation {
                locationAnnotation.coordinate = coordinate
            } else {
                let annotation = MKPointAnnotation()
                annotation.coordinate = coordinate
                annotation.title = "Forecast location"
                locationAnnotation = annotation
                map.addAnnotation(annotation)
            }
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard annotation === locationAnnotation else { return nil }
            let identifier = "ForecastLocationMarker"
            let marker = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? MKMarkerAnnotationView
                ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: identifier)
            marker.annotation = annotation
            marker.markerTintColor = .systemBlue
            marker.glyphImage = UIImage(systemName: "location.fill")
            marker.glyphTintColor = .white
            marker.displayPriority = .required
            marker.canShowCallout = true
            return marker
        }

        func updateFrame(path: String?, host: String, on map: MKMapView) {
            if let path {
                install(path: path, host: host, on: map)
            } else if currentTemplate == nil {
                Task {
                    guard let catalog = try? await RadarFrameCatalog.fetch(),
                          let latest = catalog.frames.filter({ $0.time <= Int(Date().timeIntervalSince1970) }).last else { return }
                    await MainActor.run { install(path: latest.path, host: catalog.host, on: map) }
                }
            }
        }

        private func install(path: String, host: String, on map: MKMapView) {
            let template = "\(host)\(path)/256/{z}/{x}/{y}/2/1_1.png"
            guard template != currentTemplate else { return }
            currentTemplate = template
            if let overlay { map.removeOverlay(overlay) }
            let tiles = MKTileOverlay(urlTemplate: template)
            tiles.canReplaceMapContent = false
            overlay = tiles
            map.addOverlay(tiles, level: .aboveLabels)
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tiles = overlay as? MKTileOverlay { return MKTileOverlayRenderer(tileOverlay: tiles) }
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}
