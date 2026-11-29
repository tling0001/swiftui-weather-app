import SwiftUI
import CoreLocation

struct ContentView: View {
    @StateObject private var locationManager = LocationManager()
    @State private var weather: WeatherSnapshot?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showingSearch = false
    @State private var selectedPlace: GeocodingResult?
    @State private var lastLocationRequest = false
    private let service = WeatherService()

    var body: some View {
        ZStack {
            WeatherBackdrop(isDay: weather?.current.isDay ?? true, code: weather?.current.weatherCode ?? 0)
                .ignoresSafeArea()

            Group {
                if let weather {
                    weatherContent(weather)
                } else if isLoading {
                    ProgressView("Finding your forecast…")
                        .tint(.white)
                        .foregroundStyle(.white)
                } else {
                    welcomeView
                }
            }
        }
        .foregroundStyle(.white)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            if weather == nil { await loadDefaultWeather() }
        }
        .onChange(of: locationManager.coordinate?.latitude) { _, _ in
            guard lastLocationRequest, let coordinate = locationManager.coordinate else { return }
            Task { await loadWeather(latitude: coordinate.latitude, longitude: coordinate.longitude, name: "My Location") }
        }
        .sheet(isPresented: $showingSearch) {
            CitySearchSheet { place in
                Task {
                    await loadWeather(latitude: place.latitude, longitude: place.longitude, name: place.name, country: place.country ?? "")
                }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.regularMaterial)
        }
        .alert("Unable to load weather", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "Please try again.")
        }
    }

    private var welcomeView: some View {
        VStack(spacing: 22) {
            Image(systemName: "cloud.sun.fill")
                .font(.system(size: 76, weight: .light))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .yellow)
            Text("Weather, at a glance")
                .font(.largeTitle.bold())
            Text("A little clarity for whatever the day brings.")
                .font(.body)
                .foregroundStyle(.white.opacity(0.78))
                .multilineTextAlignment(.center)
            Button {
                showingSearch = true
            } label: {
                Label("Choose a city", systemImage: "magnifyingglass")
                    .font(.headline)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 15)
                    .background(.regularMaterial, in: Capsule())
            }
            .tint(.white)
        }
        .padding(32)
    }

    private func weatherContent(_ weather: WeatherSnapshot) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 22) {
                header(weather)
                currentConditions(weather)
                hourlySection(weather)
                forecastSection(weather)
                conditionsGrid(weather)
                attribution
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 36)
        }
        .refreshable { await reload(weather) }
    }

    private func header(_ weather: WeatherSnapshot) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(weather.name)
                    .font(.largeTitle.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.76))
            }
            Spacer(minLength: 8)
            HStack(spacing: 10) {
                roundButton("magnifyingglass", label: "Search places") { showingSearch = true }
                roundButton("location.fill", label: "Use current location") {
                    lastLocationRequest = true
                    locationManager.requestLocation()
                }
            }
        }
    }

    private func currentConditions(_ weather: WeatherSnapshot) -> some View {
        VStack(spacing: 4) {
            Image(systemName: WeatherSymbol.symbol(for: weather.current.weatherCode, isDay: weather.current.isDay))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .yellow.opacity(0.95))
                .font(.system(size: 76, weight: .light))
                .symbolEffect(. breathe, options: .nonRepeating)
                .padding(.bottom, 4)
            Text("\(Int(weather.current.temperature.rounded()))°")
                .font(.system(size: 92, weight: .thin, design: .rounded))
                .contentTransition(.numericText())
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text(WeatherSymbol.description(for: weather.current.weatherCode))
                .font(.title3.medium())
            Text("H: \(Int(weather.current.high.rounded()))°  L: \(Int(weather.current.low.rounded()))°")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.78))
                .padding(.top, 2)
            Text("Feels like \(Int(weather.current.feelsLike.rounded()))°")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Current weather, \(Int(weather.current.temperature)) degrees, \(WeatherSymbol.description(for: weather.current.weatherCode))")
    }

    private func hourlySection(_ weather: WeatherSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionTitle("HOURLY FORECAST", symbol: "clock")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(weather.hourly) { hour in
                        VStack(spacing: 12) {
                            Text(hour.hourLabel)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.white.opacity(0.8))
                            Image(systemName: WeatherSymbol.symbol(for: hour.weatherCode))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, .yellow)
                                .font(.title2)
                            Text("\(Int(hour.temperature.rounded()))°")
                                .font(.headline)
                            if hour.precipitationProbability > 0 {
                                Text("\(hour.precipitationProbability)%")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.cyan)
                            } else {
                                Text(" ")
                                    .font(.caption2)
                            }
                        }
                        .frame(width: 62)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .glassPanel()
    }

    private func forecastSection(_ weather: WeatherSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("7-DAY FORECAST", symbol: "calendar")
            ForEach(Array(weather.daily.enumerated()), id: \.element.id) { index, day in
                HStack(spacing: 12) {
                    Text(day.dayLabel)
                        .font(.subheadline.weight(.medium))
                        .frame(width: 82, alignment: .leading)
                    Image(systemName: WeatherSymbol.symbol(for: day.weatherCode))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .yellow)
                        .font(.title3)
                        .frame(width: 30)
                    if day.precipitationProbability > 10 {
                        Text("\(day.precipitationProbability)%")
                            .font(.caption)
                            .foregroundStyle(.cyan)
                            .frame(width: 34, alignment: .trailing)
                    } else {
                        Text(" ")
                            .frame(width: 34)
                    }
                    Text("\(Int(day.low.rounded()))°")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.72))
                        .frame(width: 34, alignment: .trailing)
                    GeometryReader { proxy in
                        let range = max(weather.daily.map(\.high).max()! - weather.daily.map(\.low).min()!, 1)
                        let start = (day.low - weather.daily.map(\.low).min()!) / range
                        let width = (day.high - day.low) / range
                        Capsule()
                            .fill(.white.opacity(0.18))
                            .overlay(alignment: .leading) {
                                Capsule()
                                    .fill(LinearGradient(colors: [.cyan.opacity(0.8), .yellow], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(proxy.size.width * width, 12))
                                    .offset(x: proxy.size.width * start)
                            }
                    }
                    .frame(height: 5)
                    Text("\(Int(day.high.rounded()))°")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 34, alignment: .trailing)
                }
                if index != weather.daily.count - 1 {
                    Divider().overlay(.white.opacity(0.14))
                }
            }
        }
        .glassPanel()
    }

    private func conditionsGrid(_ weather: WeatherSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("WEATHER DETAILS", symbol: "square.grid.2x2")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                detailTile("UV INDEX", value: String(format: "%.1f", weather.current.uvIndex), symbol: "sun.max", note: uvDescription(weather.current.uvIndex))
                detailTile("WIND", value: "\(Int(weather.current.windSpeed.rounded())) mph", symbol: "wind", note: "Current wind")
                detailTile("HUMIDITY", value: "\(weather.current.humidity)%", symbol: "humidity", note: "Relative humidity")
                detailTile("PRECIPITATION", value: String(format: "%.2f in", weather.current.precipitation), symbol: "drop", note: "Current amount")
                detailTile("SUNRISE", value: clockLabel(weather.current.sunrise), symbol: "sunrise", note: "Local time")
                detailTile("SUNSET", value: clockLabel(weather.current.sunset), symbol: "sunset", note: "Local time")
            }
        }
    }

    private var attribution: some View {
        HStack(spacing: 5) {
            Image(systemName: "cloud")
            Text("Weather data by Open-Meteo")
        }
        .font(.caption2)
        .foregroundStyle(.white.opacity(0.6))
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    private func sectionTitle(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.bold))
            .tracking(1.1)
            .foregroundStyle(.white.opacity(0.78))
    }

    private func detailTile(_ title: String, value: String, symbol: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.semibold))
                .tracking(0.5)
                .foregroundStyle(.white.opacity(0.72))
            Text(value)
                .font(.title2.weight(.semibold))
                .contentTransition(.numericText())
            Text(note)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.65))
        }
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .leading)
        .padding(15)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.13), lineWidth: 1)
        }
    }

    private func roundButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 1))
        }
        .tint(.white)
        .accessibilityLabel(label)
    }

    private func uvDescription(_ value: Double) -> String {
        switch value {
        case ..<3: "Low"
        case ..<6: "Moderate"
        case ..<8: "High"
        case ..<11: "Very high"
        default: "Extreme"
        }
    }

    private func clockLabel(_ value: String) -> String {
        guard let date = ISO8601DateFormatter.local.date(from: value) else { return "—" }
        return date.formatted(date: .omitted, time: .shortened)
    }

    private func loadDefaultWeather() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let results = try await service.searchPlaces("Burbank")
            guard let place = results.first else { throw WeatherServiceError.noResults }
            weather = try await service.forecast(latitude: place.latitude, longitude: place.longitude, placeName: place.name, country: place.country ?? "")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadWeather(latitude: Double, longitude: Double, name: String, country: String = "") async {
        isLoading = true
        defer { isLoading = false }
        do {
            withAnimation(.smooth(duration: 0.45)) {
                weather = nil
            }
            weather = try await service.forecast(latitude: latitude, longitude: longitude, placeName: name, country: country)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func reload(_ snapshot: WeatherSnapshot) async {
        do {
            let refreshed = try await service.forecast(latitude: snapshot.latitude, longitude: snapshot.longitude, placeName: snapshot.name, country: snapshot.country)
            withAnimation(.smooth) { weather = refreshed }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct WeatherBackdrop: View {
    let isDay: Bool
    let code: Int

    private var colors: [Color] {
        if code >= 95 { return [Color(red: 0.16, green: 0.20, blue: 0.38), Color(red: 0.10, green: 0.12, blue: 0.25)] }
        if code >= 61 { return [Color(red: 0.24, green: 0.38, blue: 0.54), Color(red: 0.12, green: 0.20, blue: 0.34)] }
        if !isDay { return [Color(red: 0.10, green: 0.16, blue: 0.34), Color(red: 0.04, green: 0.08, blue: 0.19)] }
        return [Color(red: 0.20, green: 0.48, blue: 0.72), Color(red: 0.34, green: 0.62, blue: 0.78), Color(red: 0.22, green: 0.38, blue: 0.57)]
    }

    var body: some View {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(alignment: .topTrailing) {
                Circle()
                    .fill(.white.opacity(isDay ? 0.10 : 0.045))
                    .frame(width: 280, height: 280)
                    .blur(radius: 65)
                    .offset(x: 100, y: -90)
            }
    }
}

private extension View {
    func glassPanel() -> some View {
        self
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(.white.opacity(0.14), lineWidth: 1)
            }
    }
}

private struct CitySearchSheet: View {
    let onSelect: (GeocodingResult) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [GeocodingResult] = []
    @State private var isSearching = false
    @State private var errorMessage: String?
    private let service = WeatherService()

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search city or place", text: $query)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit { Task { await search() } }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            results = []
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                        }
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(14)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 16))

                if isSearching {
                    ProgressView().padding(.top, 24)
                } else if let errorMessage {
                    ContentUnavailableView(errorMessage, systemImage: "location.slash")
                } else if results.isEmpty {
                    ContentUnavailableView("Find a place", systemImage: "globe.americas", description: Text("Search for a city to see its forecast."))
                } else {
                    List(results) { place in
                        Button {
                            onSelect(place)
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "mappin.and.ellipse")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 28)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(place.name).foregroundStyle(.primary)
                                    Text(place.subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .listStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .padding(20)
            .navigationTitle("Search location")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func search() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSearching = true
        errorMessage = nil
        defer { isSearching = false }
        do {
            results = try await service.searchPlaces(trimmed)
            if results.isEmpty { errorMessage = "No places found" }
        } catch {
            errorMessage = "Search unavailable. Try again."
        }
    }
}
