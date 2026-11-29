import SwiftUI
import CoreLocation
import WidgetKit

struct ContentView: View {
    @StateObject private var locationManager = LocationManager()
    @State private var weather: WeatherSnapshot?
    @State private var currentLocationWeather: WeatherSnapshot?
    @State private var isLoading = false
    @State private var showingSearch = false
    @State private var selectedSection: AtmosSection? = .weather
    @State private var errorMessage: String?
    @AppStorage("lastForecastUpdatedAt") private var lastUpdatedTimestamp = 0.0
    private var lastUpdatedAt: Date? { lastUpdatedTimestamp > 0 ? Date(timeIntervalSince1970: lastUpdatedTimestamp) : nil }
    @AppStorage("savedWeatherPlaces") private var savedPlacesJSON = "[]"
    @AppStorage("temperatureUnit") private var temperatureRaw = TemperatureUnit.fahrenheit.rawValue
    @AppStorage("windUnit") private var windRaw = WindUnit.mph.rawValue
    @AppStorage("precipitationUnit") private var precipitationRaw = PrecipitationUnit.inch.rawValue

    private let service = WeatherService()
    private var temperatureUnit: TemperatureUnit { TemperatureUnit(rawValue: temperatureRaw) ?? .fahrenheit }
    private var windUnit: WindUnit { WindUnit(rawValue: windRaw) ?? .mph }
    private var precipitationUnit: PrecipitationUnit { PrecipitationUnit(rawValue: precipitationRaw) ?? .inch }
    private var savedPlaces: [SavedWeatherPlace] {
        guard let data = savedPlacesJSON.data(using: .utf8),
              let values = try? JSONDecoder().decode([SavedWeatherPlace].self, from: data) else { return [] }
        return values
    }

    var body: some View {
        NavigationSplitView {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .center) {
                        Text("Weather")
                            .font(.largeTitle.weight(.semibold))
                        Spacer()
                        Button { showingSearch = true } label: {
                            Image(systemName: "plus")
                                .font(.title3.weight(.semibold))
                                .frame(width: 44, height: 44)
                                .background(.regularMaterial, in: Circle())
                                .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Add a place")
                    }
                    .padding(.top, 8)

                    VStack(alignment: .leading, spacing: 11) {
                        sidebarSectionTitle("CURRENT LOCATION", symbol: "location.circle")
                        if let currentLocationWeather {
                            Button {
                                selectCurrentLocation()
                            } label: {
                                HStack(spacing: 13) {
                                    Image(systemName: WeatherSymbol.symbol(for: currentLocationWeather.current.weatherCode, isDay: currentLocationWeather.current.isDay))
                                        .symbolRenderingMode(.multicolor)
                                        .font(.system(size: 31))
                                        .frame(width: 42, height: 42)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(currentLocationWeather.name)
                                            .font(.headline)
                                            .lineLimit(1)
                                        Text(WeatherSymbol.description(for: currentLocationWeather.current.weatherCode))
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                        Text("H: \(Int(currentLocationWeather.current.high.rounded()))°  L: \(Int(currentLocationWeather.current.low.rounded()))°")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 4)
                                    Text("\(Int(currentLocationWeather.current.temperature.rounded()))\(temperatureUnit.symbol)")
                                        .font(.system(size: 29, weight: .regular, design: .rounded))
                                        .monospacedDigit()
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 15)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(selectedSection == .weather ? Color.primary.opacity(0.055) : Color.clear, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
                                .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 25, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button { locationManager.requestLocation() } label: {
                                Label("Use current location", systemImage: "location.fill")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(16)
                                    .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 25, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    VStack(alignment: .leading, spacing: 11) {
                        HStack {
                            sidebarSectionTitle("SAVED LOCATIONS", symbol: "mappin.and.ellipse")
                            Spacer()
                            Text("\(savedPlaces.count)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        if savedPlaces.isEmpty {
                            ContentUnavailableView("No saved locations", systemImage: "mappin.and.ellipse", description: Text("Add cities to keep an eye on their weather."))
                                .frame(minHeight: 150)
                        } else {
                            ForEach(savedPlaces) { place in
                                SavedCityRow(
                                    place: place,
                                    temperatureUnit: temperatureUnit,
                                    windUnit: windUnit,
                                    precipitationUnit: precipitationUnit
                                ) {
                                    selectPlace(place)
                                }
                                .background(selectedSection == .place(place.id) ? Color.primary.opacity(0.055) : Color.clear, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                                .contextMenu {
                                    Button(role: .destructive) { remove(place) } label: {
                                        Label("Remove location", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }

                    Button {
                        selectedSection = .settings
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 13)
                            .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
            .navigationSplitViewColumnWidth(min: 275, ideal: 320, max: 380)
        } detail: {
            NavigationStack {
                Group {
                    if selectedSection == .settings {
                        settingsView
                    } else {
                        dashboard
                    }
                }
                .navigationTitle(selectedSection == .settings ? "Settings" : (weather?.name ?? "Weather"))
                .navigationBarTitleDisplayMode(.large)
                .toolbar {
                    if selectedSection != .settings {
                        ToolbarItemGroup(placement: .topBarTrailing) {
                            if let weather {
                                Button {
                                    Task { await reload(weather) }
                                } label: {
                                    if isLoading { ProgressView().controlSize(.small) }
                                    else { Image(systemName: "arrow.clockwise") }
                                }
                                .disabled(isLoading)
                                .accessibilityLabel("Refresh forecast")
                            }
                            Button { locationManager.requestLocation() } label: { Image(systemName: "location.fill") }
                                .accessibilityLabel("Use current location")
                        }
                    }
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .task {
            if weather == nil { await loadDefaultWeather() }
        }
        .onChange(of: locationManager.coordinate?.latitude) { _, _ in
            guard let coordinate = locationManager.coordinate else { return }
            Task {
                await loadWeather(latitude: coordinate.latitude, longitude: coordinate.longitude, name: "My Location")
                currentLocationWeather = weather
            }
        }
        .sheet(isPresented: $showingSearch) {
            CitySearchSheet { place in
                selectedSection = .weather
                Task {
                    await loadWeather(latitude: place.latitude, longitude: place.longitude, name: place.name, country: place.country ?? "")
                    let saved = SavedWeatherPlace(place)
                    if !savedPlaces.contains(saved) { save(savedPlaces + [saved]) }
                }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.regularMaterial)
        }
        .alert("Weather unavailable", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "Please try again.") }
    }

    private var dashboard: some View {
        Group {
            if let weather {
                GeometryReader { geometry in
                    let wide = geometry.size.width >= 720
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 20) {
                            hero(weather)
                            weatherBrief(weather)
                            if wide {
                                HStack(alignment: .top, spacing: 18) {
                                    LazyVStack(spacing: 18) {
                                        hourlyCard(weather)
                                        detailsGrid(weather, columns: 2)
                                    }
                                    LazyVStack(spacing: 18) {
                                        forecastCard(weather)
                                    }
                                }
                            } else {
                                hourlyCard(weather)
                                forecastCard(weather)
                                detailsGrid(weather, columns: 2)
                            }
                            attribution
                        }
                        .frame(maxWidth: 1040)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, wide ? 28 : 18)
                        .padding(.top, 12)
                        .padding(.bottom, 32)
                    }
                    .refreshable { await reload(weather) }
                    .safeAreaInset(edge: .bottom, alignment: .trailing, spacing: 0) {
                        Button { showingSearch = true } label: {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 21, weight: .semibold))
                                .foregroundStyle(.primary)
                                .frame(width: 58, height: 58)
                                .glassEffect(.regular.interactive(), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Search places")
                        .padding(.trailing, 20)
                        .padding(.bottom, 12)
                    }
                }
            } else if isLoading {
                ContentUnavailableView {
                    ProgressView()
                } description: {
                    Text("Loading your local forecast")
                }
            } else {
                ContentUnavailableView("Weather is ready when you are", systemImage: "cloud.sun", description: Text("Search for a city or use your current location to get started."))
                    .overlay(alignment: .bottom) {
                        Button { showingSearch = true } label: {
                            Label("Search for places", systemImage: "magnifyingglass")
                                .font(.headline)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 14)
                                .foregroundStyle(.white)
                                .background(Color.blue, in: Capsule())
                                .overlay(Capsule().stroke(.white.opacity(0.28), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .shadow(color: .black.opacity(0.18), radius: 12, y: 5)
                        .padding(.bottom, 80)
                    }
            }
        }
        .background(WeatherBackdrop(isDay: weather?.current.isDay ?? true, code: weather?.current.weatherCode ?? 0).ignoresSafeArea())
    }

    private func hero(_ weather: WeatherSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(weather.locationTitle)
                        .font(.title2.weight(.semibold))
                        .lineLimit(1)
                    Text(Date.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.76))
                    Text(lastUpdatedAt.map { "Updated \($0.formatted(date: .omitted, time: .shortened))" } ?? "Updating forecast…")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.68))
                }
                Spacer()
                Button {
                    toggleSaved(weather)
                } label: {
                    Image(systemName: isSaved(weather) ? "star.fill" : "star")
                        .font(.title3)
                        .frame(width: 42, height: 42)
                        .background(.white.opacity(0.13), in: Circle())
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isSaved(weather) ? "Remove from saved places" : "Save this place")
            }

            HStack(alignment: .center, spacing: 8) {
                Text("\(Int(weather.current.temperature.rounded()))\(temperatureUnit.symbol)")
                    .font(.system(size: 104, weight: .thin, design: .rounded))
                    .contentTransition(.numericText())
                    .minimumScaleFactor(0.55)
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: 0)
                Image(systemName: WeatherSymbol.symbol(for: weather.current.weatherCode, isDay: weather.current.isDay))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .yellow)
                    .font(.system(size: 82, weight: .light))
                    .symbolEffect(.breathe, options: .nonRepeating)
                    .frame(width: 112, height: 104)
            }

            Text(WeatherSymbol.description(for: weather.current.weatherCode))
                .font(.title3.weight(.semibold))
            HStack(spacing: 12) {
                Label("Feels like \(Int(weather.current.feelsLike.rounded()))°", systemImage: "thermometer.medium")
                Text("H: \(Int(weather.current.high.rounded()))°")
                Text("L: \(Int(weather.current.low.rounded()))°")
            }
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.82))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func weatherBrief(_ weather: WeatherSnapshot) -> some View {
        let nearTerm = Array(weather.hourly.prefix(6))
        let wettestHour = nearTerm.max(by: { $0.precipitationProbability < $1.precipitationProbability })
        let message: String
        if let wettestHour, wettestHour.precipitationProbability >= 40 {
            message = "There is a \(wettestHour.precipitationProbability)% chance of precipitation around \(wettestHour.hourLabel)."
        } else if WeatherSymbol.description(for: weather.current.weatherCode) == "Clear" || WeatherSymbol.description(for: weather.current.weatherCode) == "Mostly clear" {
            message = "A mostly clear stretch is expected over the next few hours."
        } else {
            message = "Conditions are expected to stay \(WeatherSymbol.description(for: weather.current.weatherCode).lowercased()) over the next few hours."
        }

        return VStack(alignment: .leading, spacing: 8) {
            Label("Weather Brief", systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func hourlyCard(_ weather: WeatherSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeading("Hourly forecast", symbol: "clock")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(weather.hourly.prefix(24)) { hour in
                        VStack(spacing: 11) {
                            Text(hour.id == weather.hourly.first?.id ? "NOW" : hour.hourLabel.uppercased())
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(hour.id == weather.hourly.first?.id ? .primary : .secondary)
                                .lineLimit(1)
                            Image(systemName: WeatherSymbol.symbol(for: hour.weatherCode))
                                .symbolRenderingMode(.multicolor)
                                .font(.system(size: 23))
                                .frame(height: 28)
                            Text("\(Int(hour.temperature.rounded()))\(temperatureUnit.symbol)")
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                            if hour.precipitationProbability > 0 {
                                Label("\(hour.precipitationProbability)%", systemImage: "drop.fill")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.cyan)
                                    .lineLimit(1)
                            } else {
                                Text(" ")
                                    .font(.caption2)
                            }
                        }
                        .frame(width: 58)
                        .padding(.vertical, 4)
                    }
                }
            }
            .contentMargins(.trailing, 2)
        }
        .contentCard()
    }

    private func forecastCard(_ weather: WeatherSnapshot) -> some View {
        let days = Array(weather.daily.prefix(10))
        let rangeLow = days.map(\.low).min() ?? 0
        let rangeHigh = days.map(\.high).max() ?? 1
        let totalRange = max(rangeHigh - rangeLow, 1)

        return VStack(alignment: .leading, spacing: 16) {
            sectionHeading("10-day forecast", symbol: "calendar")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(days) { day in
                        VStack(spacing: 11) {
                            Text(day.dayLabel == "Today" ? "TODAY" : String(day.dayLabel.prefix(3)).uppercased())
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Image(systemName: WeatherSymbol.symbol(for: day.weatherCode))
                                .symbolRenderingMode(.multicolor)
                                .font(.system(size: 23))
                                .frame(height: 28)
                            if day.precipitationProbability > 0 {
                                Label("\(day.precipitationProbability)%", systemImage: "drop.fill")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.cyan)
                                    .lineLimit(1)
                            } else {
                                Text(" ")
                                    .font(.caption2)
                            }
                            Text("\(Int(day.high.rounded()))\(temperatureUnit.symbol)")
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                            GeometryReader { geometry in
                                let lower = (day.low - rangeLow) / totalRange
                                let upper = (day.high - rangeLow) / totalRange
                                ZStack(alignment: .bottom) {
                                    Capsule().fill(.quaternary)
                                    Capsule()
                                        .fill(LinearGradient(colors: [.cyan, .orange], startPoint: .bottom, endPoint: .top))
                                        .frame(height: max(7, geometry.size.height * (upper - lower)))
                                        .offset(y: -geometry.size.height * lower)
                                }
                            }
                            .frame(width: 5, height: 34)
                            Text("\(Int(day.low.rounded()))\(temperatureUnit.symbol)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        .frame(width: 66)
                        .padding(.vertical, 6)
                    }
                }
            }
        }
        .contentCard()
    }

    private func detailsGrid(_ weather: WeatherSnapshot, columns: Int) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeading("Weather details", symbol: "square.grid.2x2")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
                detail("UV INDEX", value: String(format: "%.1f", weather.current.uvIndex), symbol: "sun.max", note: uvDescription(weather.current.uvIndex))
                detail("WIND", value: "\(Int(weather.current.windSpeed.rounded())) \(windUnit == .mph ? "mph" : "km/h")", symbol: "wind", note: "Current wind")
                detail("HUMIDITY", value: "\(weather.current.humidity)%", symbol: "humidity", note: "Relative humidity")
                detail("PRECIPITATION", value: precipitationLabel(weather.current.precipitation), symbol: "drop", note: "Current amount")
                detail("SUNRISE", value: clockLabel(weather.current.sunrise), symbol: "sunrise", note: "Local time")
                detail("SUNSET", value: clockLabel(weather.current.sunset), symbol: "sunset", note: "Local time")
            }
            radarCard(weather)
            AlertsListView(weather: weather)
        }
        .contentCard()
    }

    private func radarCard(_ weather: WeatherSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeading("Precipitation radar", symbol: "map")
            RainRadarMap(coordinate: CLLocationCoordinate2D(latitude: weather.latitude, longitude: weather.longitude))
                .frame(maxWidth: .infinity, minHeight: 250, maxHeight: 300)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            Text("Latest available radar imagery. Pan and zoom to explore nearby precipitation.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func sidebarSectionTitle(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .tracking(0.65)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
    }

    private func detail(_ title: String, value: String, symbol: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(value).font(.title2.weight(.semibold)).contentTransition(.numericText())
            Text(note).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 100, alignment: .leading)
        .padding(14)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var settingsView: some View {
        Form {
            Section("Temperature") {
                Picker("Temperature", selection: $temperatureRaw) {
                    ForEach(TemperatureUnit.allCases) { unit in Text(unit.title).tag(unit.rawValue) }
                }
                .pickerStyle(.inline)
            }
            Section("Wind speed") {
                Picker("Wind", selection: $windRaw) {
                    ForEach(WindUnit.allCases) { unit in Text(unit.title).tag(unit.rawValue) }
                }
                .pickerStyle(.inline)
            }
            Section("Precipitation") {
                Picker("Precipitation", selection: $precipitationRaw) {
                    ForEach(PrecipitationUnit.allCases) { unit in Text(unit.title).tag(unit.rawValue) }
                }
                .pickerStyle(.inline)
            }
            Section("About Atmos") {
                LabeledContent("Weather data", value: "Open-Meteo")
                LabeledContent("Radar", value: "RainViewer")
                LabeledContent("Alerts", value: "US National Weather Service")
                LabeledContent("Minimum OS", value: "iOS 26")
            }
        }
    }

    private var attribution: some View {
        Text("Weather data by Open-Meteo")
            .font(.caption2).foregroundStyle(.white.opacity(0.68))
            .frame(maxWidth: .infinity).padding(.top, 4)
    }

    private func sectionHeading(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol).font(.headline)
    }

    private func selectCurrentLocation() {
        guard let snapshot = currentLocationWeather else {
            locationManager.requestLocation()
            return
        }
        withAnimation(.smooth(duration: 0.25)) {
            weather = snapshot
            selectedSection = .weather
        }
    }

    private func selectPlace(_ place: SavedWeatherPlace) {
        withAnimation(.smooth(duration: 0.2)) {
            selectedSection = .place(place.id)
        }
        Task {
            await loadWeather(latitude: place.latitude, longitude: place.longitude, name: place.name, country: place.country)
        }
    }

    private func loadDefaultWeather() async {
        isLoading = true
        defer { isLoading = false }
        do {
            await loadWeather(latitude: 34.1808, longitude: -118.3090, name: "Burbank", country: "United States")
            currentLocationWeather = weather
        } catch { errorMessage = error.localizedDescription }
    }

    private func loadWeather(latitude: Double, longitude: Double, name: String, country: String = "") async {
        isLoading = true
        defer { isLoading = false }
        do {
            let snapshot = try await service.forecast(
                latitude: latitude, longitude: longitude, placeName: name, country: country,
                temperatureUnit: temperatureUnit, windUnit: windUnit, precipitationUnit: precipitationUnit
            )
            withAnimation(.smooth(duration: 0.35)) { weather = snapshot }
            lastUpdatedTimestamp = Date.now.timeIntervalSince1970
            WidgetWeatherCache.save(snapshot)
            WidgetCenter.shared.reloadAllTimelines()
        } catch { errorMessage = error.localizedDescription }
    }

    private func reload(_ snapshot: WeatherSnapshot) async {
        await loadWeather(latitude: snapshot.latitude, longitude: snapshot.longitude, name: snapshot.name, country: snapshot.country)
    }

    private var currentPlaceID: String? {
        savedPlaces.first(where: { abs($0.latitude - (weather?.latitude ?? .infinity)) < 0.0001 && abs($0.longitude - (weather?.longitude ?? .infinity)) < 0.0001 })?.id
    }
    private func sidebarSymbol(for place: SavedWeatherPlace) -> String {
        guard let weather, place.id == currentPlaceID else { return "cloud.sun.fill" }
        return WeatherSymbol.symbol(for: weather.current.weatherCode, isDay: weather.current.isDay)
    }

    private func toggleSaved(_ snapshot: WeatherSnapshot) {
        let place = SavedWeatherPlace(name: snapshot.name, country: snapshot.country, latitude: snapshot.latitude, longitude: snapshot.longitude)
        if savedPlaces.contains(place) { remove(place) }
        else { save(savedPlaces + [place]) }
    }
    private func isSaved(_ snapshot: WeatherSnapshot) -> Bool {
        savedPlaces.contains(SavedWeatherPlace(name: snapshot.name, country: snapshot.country, latitude: snapshot.latitude, longitude: snapshot.longitude))
    }
    private func save(_ places: [SavedWeatherPlace]) {
        if let data = try? JSONEncoder().encode(places), let value = String(data: data, encoding: .utf8) { savedPlacesJSON = value }
    }
    private func remove(_ place: SavedWeatherPlace) { save(savedPlaces.filter { $0.id != place.id }) }
    private func uvDescription(_ value: Double) -> String {
        switch value { case ..<3: "Low"; case ..<6: "Moderate"; case ..<8: "High"; case ..<11: "Very high"; default: "Extreme" }
    }
    private func precipitationLabel(_ value: Double) -> String {
        precipitationUnit == .inch ? String(format: "%.2f in", value) : String(format: "%.1f mm", value)
    }
    private func clockLabel(_ value: String) -> String {
        guard let date = WeatherDateFormatting.hour.date(from: value) else { return "—" }
        return date.formatted(date: .omitted, time: .shortened)
    }
}


private enum AtmosSection: Hashable {
    case weather
    case place(String)
    case settings
}

private struct SavedCityRow: View {
    let place: SavedWeatherPlace
    let temperatureUnit: TemperatureUnit
    let windUnit: WindUnit
    let precipitationUnit: PrecipitationUnit
    let onSelect: () -> Void
    @State private var snapshot: WeatherSnapshot?
    @State private var failed = false
    private let service = WeatherService()

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                Image(systemName: snapshot.map { WeatherSymbol.symbol(for: $0.current.weatherCode, isDay: $0.current.isDay) } ?? "cloud.sun.fill")
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 29))
                    .frame(width: 40, height: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text(place.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(snapshot.map { WeatherSymbol.description(for: $0.current.weatherCode) } ?? (failed ? "Forecast unavailable" : place.country.isEmpty ? "Saved location" : place.country))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if let snapshot {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(Int(snapshot.current.temperature.rounded()))\(temperatureUnit.symbol)")
                            .font(.system(size: 27, weight: .regular, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                        Text("H: \(Int(snapshot.current.high.rounded()))°  L: \(Int(snapshot.current.low.rounded()))°")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                } else if failed {
                    Image(systemName: "wifi.slash")
                        .foregroundStyle(.tertiary)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.clear, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .task(id: "\(place.id)-\(temperatureUnit.rawValue)-\(windUnit.rawValue)-\(precipitationUnit.rawValue)") {
            do {
                snapshot = try await service.forecast(
                    latitude: place.latitude,
                    longitude: place.longitude,
                    placeName: place.name,
                    country: place.country,
                    temperatureUnit: temperatureUnit,
                    windUnit: windUnit,
                    precipitationUnit: precipitationUnit
                )
                failed = false
            } catch {
                failed = true
            }
        }
    }
}

private struct AlertsListView: View {
    let weather: WeatherSnapshot
    @State private var alerts: [WeatherAlert] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    private let service = WeatherAlertsService()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Weather alerts", systemImage: "exclamationmark.triangle")
                .font(.headline)
            if isLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Checking active alerts…").font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
            } else if let errorMessage {
                Label(errorMessage, systemImage: "wifi.slash")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else if alerts.isEmpty {
                Label("No active alerts for this location", systemImage: "checkmark.seal")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(alerts) { alert in
                    NavigationLink {
                        AlertDetailView(alert: alert)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(alert.event)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(alert.severity == "Extreme" || alert.severity == "Severe" ? .red : .orange)
                            Text(alert.headline ?? alert.description ?? "Active weather alert")
                                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .task(id: weather.latitude) { await refresh() }
        .refreshable { await refresh() }
    }

    private func refresh() async {
        isLoading = true
        defer { isLoading = false }
        do {
            alerts = try await service.activeAlerts(latitude: weather.latitude, longitude: weather.longitude)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct AlertDetailView: View {
    let alert: WeatherAlert
    var body: some View {
        List {
            Section("Alert") {
                Text(alert.headline ?? alert.event).font(.headline)
                if let severity = alert.severity { LabeledContent("Severity", value: severity) }
                if let urgency = alert.urgency { LabeledContent("Urgency", value: urgency) }
                if let expires = alert.expires { LabeledContent("Expires", value: expires) }
            }
            if let description = alert.description { Section("Details") { Text(description).textSelection(.enabled) } }
            if let instruction = alert.instruction { Section("What to do") { Text(instruction).textSelection(.enabled) } }
        }
        .navigationTitle(alert.event)
        .navigationBarTitleDisplayMode(.inline)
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
            List {
                if isSearching { ProgressView().frame(maxWidth: .infinity) }
                else if let errorMessage { ContentUnavailableView(errorMessage, systemImage: "location.slash") }
                else if results.isEmpty { ContentUnavailableView("Find a place", systemImage: "globe.americas", description: Text("Search for a city to see its forecast.")) }
                ForEach(results) { place in
                    Button {
                        onSelect(place)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(place.name).font(.headline).foregroundStyle(.primary)
                            Text(place.subtitle).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Search places")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "City or place")
            .onChange(of: query) { _, value in
                Task { await search(value) }
            }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
    private func search(_ value: String) async {
        guard value.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 else { results = []; return }
        isSearching = true
        defer { isSearching = false }
        do { results = try await service.searchPlaces(value); errorMessage = nil }
        catch { errorMessage = error.localizedDescription }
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
                Circle().fill(.white.opacity(isDay ? 0.10 : 0.045)).frame(width: 280, height: 280).blur(radius: 65).offset(x: 100, y: -90)
            }
    }
}
private extension View {
    func contentCard() -> some View {
        self.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}
