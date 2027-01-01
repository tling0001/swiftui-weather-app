import SwiftUI
import CoreLocation
import WidgetKit
import UniformTypeIdentifiers
import Charts

struct ContentView: View {
    @StateObject private var locationManager = LocationManager()
    @State private var weather: WeatherSnapshot?
    @State private var activeAlerts: [WeatherAlert] = []
    @State private var alertsErrorMessage: String?
    @State private var weatherRequestID = UUID()
    @State private var alertRequestID = UUID()
    @State private var currentLocationWeather: WeatherSnapshot?
    @State private var isLoading = false
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var showingSearch = false
    @State private var showingPlaceSwitcher = false
    @State private var isFollowingCurrentLocation = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme
    @State private var sidebarSearchQuery = ""
    @FocusState private var isSidebarSearchFocused: Bool
    @State private var sidebarSearchResults: [GeocodingResult] = []
    @State private var isSearchingSidebar = false
    @State private var sidebarSearchError: String?
    @State private var selectedWeatherDetail: String?
    @State private var draggedWeatherDetail: String?
    @State private var draggedPlaceID: String?
    @State private var searchDestination: GeocodingResult?
    @State private var showingSearchDestination = false
    @State private var isSavedLocationsExpanded = false
    @State private var navigationResetID = UUID()
    @State private var selectedTabletForecastDayID: DailyForecast.ID?
    @AppStorage("weatherDetailsOrder") private var weatherDetailsOrderJSON = "[]"
    @State private var errorMessage: String?
    @State private var suppressWeatherBrief = false
    @State private var showingRadarDetails = false
    @AppStorage("lastForecastUpdatedAt") private var lastUpdatedTimestamp = 0.0
    private var lastUpdatedAt: Date? { lastUpdatedTimestamp > 0 ? Date(timeIntervalSince1970: lastUpdatedTimestamp) : nil }
    @AppStorage("savedWeatherPlaces") private var savedPlacesJSON = "[]"
    @AppStorage("hasCompletedInitialWeatherSelection") private var hasCompletedInitialWeatherSelection = false
    @AppStorage("lastWeatherLatitude") private var lastWeatherLatitude = 0.0
    @AppStorage("lastWeatherLongitude") private var lastWeatherLongitude = 0.0
    @AppStorage("lastWeatherName") private var lastWeatherName = ""
    @AppStorage("lastWeatherCountry") private var lastWeatherCountry = ""
    @AppStorage("lastWeatherWasCurrentLocation") private var lastWeatherWasCurrentLocation = false
    @AppStorage("temperatureUnit") private var temperatureRaw = TemperatureUnit.fahrenheit.rawValue
    @AppStorage("windUnit") private var windRaw = WindUnit.mph.rawValue
    @AppStorage("precipitationUnit") private var precipitationRaw = PrecipitationUnit.inch.rawValue
    @AppStorage("tabletDashboardLayout") private var tabletDashboardLayout = "pixel"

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
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebarContent
                .environment(\.colorScheme, sidebarColorScheme)
                .task(id: sidebarSearchQuery) {
                    guard horizontalSizeClass == .regular else { return }
                    await searchSidebarPlaces(sidebarSearchQuery)
                }
                .navigationSplitViewColumnWidth(min: 270, ideal: 292, max: 340)
        } detail: {
            NavigationStack {
                dashboard
                    .id(weather.map { "\($0.latitude),\($0.longitude)" } ?? "no-weather")
                    .navigationTitle("")
                    .navigationBarTitleDisplayMode(.large)
            }
            .environment(\.colorScheme, dashboardColorScheme)
            .toolbarColorScheme(dashboardColorScheme, for: .navigationBar)
            .id(navigationResetID)
        }
        .navigationSplitViewStyle(.balanced)
        // Catch drops that land in empty space or outside a reorder target.
        // The item remains in its last valid slot and is made visible again.
        .onDrop(of: [UTType.text], delegate: DragReorderCleanupDelegate(
            weatherDetail: $draggedWeatherDetail,
            savedPlace: $draggedPlaceID
        ))
        .onDisappear {
            draggedWeatherDetail = nil
            draggedPlaceID = nil
        }
        .sheet(isPresented: Binding(get: { selectedWeatherDetail != nil }, set: { if !$0 { selectedWeatherDetail = nil } })) {
            if let selectedWeatherDetail, let weather {
                WeatherDetailSheet(title: selectedWeatherDetail, weather: weather,
                    windUnit: windUnit, precipitationUnit: precipitationUnit)
                    .environment(\.colorScheme, AtmosWeatherTheme.colorScheme(for: weather))
            }
        }
        .task {
            if hasCompletedInitialWeatherSelection {
                if lastWeatherWasCurrentLocation {
                    isFollowingCurrentLocation = true
                    if currentLocationIsEnabled {
                        if let coordinate = locationManager.coordinate {
                            await loadWeather(latitude: coordinate.latitude, longitude: coordinate.longitude,
                                name: "My Location", isCurrentLocation: true)
                        } else {
                            if let cached = WidgetWeatherCache.loadForecast() { weather = cached }
                            locationManager.requestLocation()
                        }
                    } else if let cached = WidgetWeatherCache.loadForecast() {
                        weather = cached
                    } else {
                        await loadDefaultWeather()
                    }
                } else if lastWeatherLatitude != 0 || lastWeatherLongitude != 0 {
                    isFollowingCurrentLocation = false
                    if let cached = WidgetWeatherCache.loadForecast(),
                       abs(cached.latitude - lastWeatherLatitude) < 0.0001,
                       abs(cached.longitude - lastWeatherLongitude) < 0.0001 {
                        weather = cached
                    }
                    await loadWeather(latitude: lastWeatherLatitude, longitude: lastWeatherLongitude,
                        name: lastWeatherName.isEmpty ? "Saved location" : lastWeatherName,
                        country: lastWeatherCountry)
                } else if let cached = WidgetWeatherCache.loadForecast() {
                    weather = cached
                    await reload(cached)
                } else {
                    await loadDefaultWeather()
                }
            } else {
                isLoading = true
                if currentLocationIsEnabled {
                    isFollowingCurrentLocation = true
                    if let coordinate = locationManager.coordinate {
                        await loadWeather(latitude: coordinate.latitude, longitude: coordinate.longitude,
                            name: "My Location", isCurrentLocation: true)
                    } else {
                        locationManager.requestLocation()
                    }
                } else {
                    isFollowingCurrentLocation = true
                    locationManager.requestLocation()
                }
            }
        }
        .onChange(of: locationManager.coordinate?.latitude) { _, _ in
            guard let coordinate = locationManager.coordinate,
                  isFollowingCurrentLocation || !hasCompletedInitialWeatherSelection else { return }
            Task {
                await loadWeather(latitude: coordinate.latitude, longitude: coordinate.longitude,
                    name: "My Location", isCurrentLocation: true)
            }
        }
        .onChange(of: locationManager.authorizationStatus) { _, status in
            if status != .authorizedAlways && status != .authorizedWhenInUse {
                currentLocationWeather = nil
                if !hasCompletedInitialWeatherSelection && status != .notDetermined {
                    Task { await loadDefaultWeather() }
                } else if isFollowingCurrentLocation && status != .notDetermined {
                    isFollowingCurrentLocation = false
                    errorMessage = "Location access is disabled. Allow access in Settings or choose a city."
                }
            } else if isFollowingCurrentLocation {
                locationManager.requestLocation()
            }
        }
        .onChange(of: locationManager.locationErrorMessage) { _, message in
            guard let message, isFollowingCurrentLocation else { return }
            if !hasCompletedInitialWeatherSelection {
                Task { await loadDefaultWeather() }
            } else {
                errorMessage = "Couldn’t determine your location: \(message)"
            }
        }
        .sheet(isPresented: $showingPlaceSwitcher) {
            PlaceSwitcherSheet(
                currentLocation: currentLocationWeather ?? (lastWeatherWasCurrentLocation ? weather : nil), savedPlaces: savedPlaces,
                temperatureUnit: temperatureUnit, windUnit: windUnit, precipitationUnit: precipitationUnit,
                fallbackColorScheme: dashboardColorScheme,
                onSelectCurrent: { await selectCurrentLocation() },
                onSelectSaved: { place in await selectSavedPlace(place) },
                onAddPlace: { place in
                    let saved = SavedWeatherPlace(place)
                    if !savedPlaces.contains(saved) { save(savedPlaces + [saved]) }
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .sheet(isPresented: $showingSearch) {
            CitySearchSheet(
                weather: weather,
                fallbackColorScheme: appColorScheme,
                onSelect: { place in await selectSearchPlace(place) },
                onAdd: { place in saveSearchPlace(place) }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .alert("Weather unavailable", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "Please try again.") }
    }

    @ViewBuilder
    private var sidebarContent: some View {
        if horizontalSizeClass == .regular {
            sidebarBaseContent
                .searchable(text: $sidebarSearchQuery, placement: .sidebar, prompt: "Search places")
                .searchFocused($isSidebarSearchFocused)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.words)
        } else {
            sidebarBaseContent
        }
    }

    @ViewBuilder
    private func precipitationDetailTile(_ title: String, weather: WeatherSnapshot, dragPreview: Bool) -> some View {
        if let today = weather.daily.first,
           WeatherSymbol.isSnowing(today.weatherCode),
           let amount = today.precipitationAmount {
            detail(title, value: precipitationLabel(amount), symbol: "snowflake", note: "Today's snowfall",
                   palette: .peach, weather: weather, dragPreview: dragPreview)
        } else {
            detail(title, value: precipitationLabel(weather.current.precipitation), symbol: "drop.fill",
                   note: "Current amount", palette: .peach, weather: weather, dragPreview: dragPreview)
        }
    }

    private var sidebarBaseContent: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                if horizontalSizeClass == .regular && tabletDashboardLayout == "classic" {
                    if sidebarSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        phoneSidebarContent
                    } else {
                        tabletSidebarSearchResults
                    }
                } else if horizontalSizeClass == .regular {
                    if let weather {
                        tabletSidebarLocationHeader(weather)
                        if sidebarSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            tabletSidebarForecast(weather)
                        } else {
                            tabletSidebarSearchResults
                        }
                        DisclosureGroup(isExpanded: $isSavedLocationsExpanded) {
                            VStack(spacing: 9) {
                                ForEach(savedPlaces) { place in
                                    NavigationLink {
                                        dashboard.task {
                                            await loadWeather(latitude: place.latitude, longitude: place.longitude,
                                                name: place.name, country: place.country)
                                        }
                                    } label: {
                                        SavedCityRow(place: place, temperatureUnit: temperatureUnit,
                                            windUnit: windUnit, precipitationUnit: precipitationUnit)
                                            .opacity(draggedPlaceID == place.id ? 0 : 1)
                                    }
                                    .buttonStyle(.plain)
                                    .onDrag {
                                        draggedPlaceID = place.id
                                        return NSItemProvider(object: place.id as NSString)
                                    } preview: { SavedPlaceDragPreview(place: place) }
                                    .onDrop(of: [UTType.text], delegate: SavedPlaceReorderDelegate(
                                        itemID: place.id,
                                        places: Binding(get: { savedPlaces }, set: { save($0) }),
                                        draggedPlaceID: $draggedPlaceID
                                    ))
                                    .contextMenu {
                                        Button(role: .destructive) { remove(place) } label: {
                                            Label("Remove location", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                            .padding(.top, 10)
                        } label: {
                            HStack {
                                Label("Saved locations", systemImage: "mappin.and.ellipse")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text("\(savedPlaces.count)")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .tint(.secondary)
                        .padding(.top, 3)
                    } else if isLoading {
                        ProgressView("Loading forecast…")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                    }
                } else {
                    phoneSidebarContent
                }
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 12 : 14)
            .padding(.top, horizontalSizeClass == .regular ? 10 : 0)
            .padding(.bottom, 24)
        }
        .background {
            AtmosPageBackground(
                isDark: weather.map { AtmosWeatherTheme.isDark($0) } ?? (sidebarColorScheme == .dark),
                weatherCode: weather?.current.weatherCode ?? 0
            )
        }
        .scrollContentBackground(.hidden)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink {
                    settingsView.environment(\.colorScheme, sidebarColorScheme)
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 17, weight: .semibold))
                }
                .accessibilityLabel("Settings")
            }
        }
        .safeAreaInset(edge: .bottom, alignment: .trailing, spacing: 0) {
            if horizontalSizeClass != .regular {
                Button { showingSearch = true } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 58, height: 58)
                        .glassEffect(.clear.interactive(), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Search places")
                .padding(.trailing, 20)
                .padding(.bottom, 12)
            }
        }
        .navigationDestination(isPresented: $showingSearchDestination) {
            if let searchDestination {
                dashboard.task {
                    await loadWeather(latitude: searchDestination.latitude, longitude: searchDestination.longitude,
                        name: searchDestination.name, country: searchDestination.country ?? "")
                }
            }
        }
    }

    @ViewBuilder
    private var phoneSidebarContent: some View {
        let displayedCurrentLocationWeather = currentLocationWeather
            ?? (currentLocationIsEnabled && lastWeatherWasCurrentLocation ? weather : nil)
        VStack(alignment: .leading, spacing: 11) {
                sidebarSectionTitle("CURRENT LOCATION", symbol: "location.circle")
                if let currentLocationWeather = displayedCurrentLocationWeather {
                    NavigationLink {
                        dashboard.task { await selectCurrentLocation() }
                    } label: {
                        HStack(spacing: 13) {
                            Image(systemName: WeatherSymbol.symbol(for: currentLocationWeather.current.weatherCode, isDay: currentLocationWeather.current.isDay))
                                .modifier(WeatherConditionSymbolStyle(weatherCode: currentLocationWeather.current.weatherCode))
                                .font(.system(size: 31))
                                .frame(width: 42, height: 42)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(currentLocationWeather.name).font(.headline).lineLimit(1)
                                Text(WeatherSymbol.description(for: currentLocationWeather.current.weatherCode))
                                    .font(.subheadline).foregroundStyle(.secondary)
                                WeatherAlertStatus(latitude: currentLocationWeather.latitude, longitude: currentLocationWeather.longitude)
                                Text("H: \(Int(currentLocationWeather.current.high.rounded()))°  L: \(Int(currentLocationWeather.current.low.rounded()))°")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            Text("\(Int(currentLocationWeather.current.temperature.rounded()))\(temperatureUnit.symbol)")
                                .font(.system(size: 29, weight: .regular, design: .rounded))
                                .monospacedDigit()
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 25, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else {
                    Button { Task { await selectCurrentLocation() } } label: {
                        Label("Use current location", systemImage: "location.fill")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 25, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
        }

        VStack(alignment: .leading, spacing: 11) {
            HStack {
                sidebarSectionTitle("SAVED LOCATIONS", symbol: "mappin.and.ellipse")
                Spacer()
                Text("\(savedPlaces.count)").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            if savedPlaces.isEmpty {
                ContentUnavailableView("No saved locations", systemImage: "mappin.and.ellipse",
                    description: Text("Add cities to keep an eye on their weather."))
                    .frame(minHeight: 150)
            } else {
                ForEach(savedPlaces) { place in
                    NavigationLink {
                        dashboard.task {
                            await loadWeather(latitude: place.latitude, longitude: place.longitude,
                                name: place.name, country: place.country)
                        }
                    } label: {
                        SavedCityRow(place: place, temperatureUnit: temperatureUnit,
                            windUnit: windUnit, precipitationUnit: precipitationUnit)
                            .opacity(draggedPlaceID == place.id ? 0.35 : 1)
                    }
                    .buttonStyle(.plain)
                    .onDrag {
                        draggedPlaceID = place.id
                        return NSItemProvider(object: place.id as NSString)
                    } preview: { SavedPlaceDragPreview(place: place) }
                    .onDrop(of: [UTType.text], delegate: SavedPlaceReorderDelegate(
                        itemID: place.id,
                        places: Binding(get: { savedPlaces }, set: { save($0) }),
                        draggedPlaceID: $draggedPlaceID
                    ))
                    .contextMenu {
                        Button(role: .destructive) { remove(place) } label: {
                            Label("Remove location", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }

    private func tabletSidebarLocationHeader(_ weather: WeatherSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 9) {
                Image(systemName: "location.fill").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(weather.locationTitle).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text("Current forecast").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(sidebarColorScheme == .dark ? Color.white.opacity(0.07) : Color.white.opacity(0.55),
                        in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
            .onTapGesture { showingPlaceSwitcher = true }

        }
    }

    @ViewBuilder
    private var tabletSidebarSearchResults: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                sidebarSectionTitle("PLACES", symbol: "magnifyingglass")
                Spacer()
                if isSearchingSidebar { ProgressView().controlSize(.small) }
            }
            if let sidebarSearchError {
                ContentUnavailableView(sidebarSearchError, systemImage: "location.slash").frame(minHeight: 120)
            } else if sidebarSearchResults.isEmpty && !isSearchingSidebar {
                ContentUnavailableView("No places found", systemImage: "map",
                    description: Text("Try another city or ZIP code.")).frame(minHeight: 120)
            } else {
                ForEach(sidebarSearchResults) { place in
                    Button { Task { await selectSearchPlace(place) } } label: { SearchPlaceRow(place: place) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    private var dashboard: some View {
        Group {
            if let weather {
                GeometryReader { geometry in
                    let wide = geometry.size.width >= 720
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: wide ? 24 : 18) {
                            if wide && tabletDashboardLayout == "pixel" { tabletHero(weather, selectedDay: selectedTabletForecastDay) } else { hero(weather) }
                            AlertsListView(weather: weather, alerts: activeAlerts, errorMessage: alertsErrorMessage) { hasPriorityAlert in
                                withAnimation(.snappy(duration: 0.25)) {
                                    suppressWeatherBrief = hasPriorityAlert
                                }
                            } onRefresh: {
                                await refreshAlerts(for: weather)
                            }
                            if !wide && !suppressWeatherBrief { weatherBrief(weather) }
                            if wide && tabletDashboardLayout == "classic" {
                                HStack(alignment: .top, spacing: 20) {
                                    LazyVStack(spacing: 12) {
                                        tabletForecastList(weather)
                                    }
                                    .frame(width: min(330, max(270, geometry.size.width * 0.31)))
                                    LazyVStack(alignment: .leading, spacing: 18) {
                                        hourlyCard(weather)
                                        detailsGrid(weather, columns: geometry.size.width >= 1100 ? 3 : 2)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .top)
                                }
                                radarCard(weather, isWide: true)
                            } else if wide {
                                hourlyCard(weather, selectedDay: selectedTabletForecastDay)
                                detailsGrid(weather, columns: 3)
                                radarCard(weather, isWide: true)
                            } else {
                                hourlyCard(weather)
                                forecastCard(weather)
                                detailsGrid(weather, columns: 2)
                                radarCard(weather)
                            }
                            attribution
                        }
                        .frame(maxWidth: wide ? 1360 : 760)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, wide ? 34 : 16)
                        .padding(.top, wide ? 22 : 10)
                        .padding(.bottom, 32)
                    }
                    .refreshable { await reload(weather) }
                }
            } else if isLoading {
                ContentUnavailableView {
                    ProgressView()
                } description: {
                    Text("Loading your local forecast")
                }
            } else {
                ContentUnavailableView("Weather is ready when you are", systemImage: "cloud.sun", description: Text("Search for a city or use your current location to get started."))
            }
        }
        .background {
            ZStack {
                WeatherBackdrop(isDay: weather?.current.isDay ?? true, code: weather?.current.weatherCode ?? 0)
                // The weather scene itself determines whether the canvas is light or dark.
                // Card surfaces use the same rule so their contrast stays consistent.
                if let weather, hasDarkWeatherCanvas(weather) {
                    LinearGradient(
                        colors: [Color(red: 0.12, green: 0.20, blue: 0.43), Color(red: 0.17, green: 0.25, blue: 0.52), Color(red: 0.035, green: 0.045, blue: 0.09)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                    .opacity(0.88)
                }
            }
            .ignoresSafeArea()
        }
        .toolbar {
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
            }
        }
        // Keep radar navigation on the same stack as the dashboard. On iPhone,
        // NavigationSplitView collapses the sidebar and detail into one stack;
        // the dashboard may be a sidebar NavigationLink destination there.
        .navigationDestination(isPresented: $showingRadarDetails) {
            if let weather { RadarDetailView(weather: weather) }
        }
        // Apply the selected location's appearance at the dashboard root as well
        // as the enclosing stack, so pushed sidebar destinations inherit it.
        .environment(\.colorScheme, weather.map { AtmosWeatherTheme.colorScheme(for: $0) } ?? appColorScheme)
        .onChange(of: weather?.latitude) { _, _ in
            selectedTabletForecastDayID = weather?.daily.first?.id
        }
        .onChange(of: weather?.longitude) { _, _ in
            selectedTabletForecastDayID = weather?.daily.first?.id
        }
    }

    private var selectedTabletForecastDay: DailyForecast? {
        guard let weather else { return nil }
        return weather.daily.first { $0.id == selectedTabletForecastDayID } ?? weather.daily.first
    }

    private func selectTabletForecastDay(_ day: DailyForecast) {
        withAnimation(.snappy(duration: 0.28)) {
            selectedTabletForecastDayID = day.id
        }
    }

    private var currentLocationIsEnabled: Bool {
        locationManager.authorizationStatus == .authorizedAlways ||
        locationManager.authorizationStatus == .authorizedWhenInUse
    }

    // The active forecast is the source of truth for weather-themed UI.
    // This keeps the sidebar, navigation chrome, and dashboard in sync when
    // switching between saved cities and the current location.
    private var dashboardColorScheme: ColorScheme {
        weather.map { AtmosWeatherTheme.colorScheme(for: $0) } ?? appColorScheme
    }

    private var sidebarColorScheme: ColorScheme {
        weather.map { AtmosWeatherTheme.colorScheme(for: $0) } ?? appColorScheme
    }

    private var appColorScheme: ColorScheme {
        guard currentLocationIsEnabled else { return colorScheme }
        if let currentLocationWeather {
            return AtmosWeatherTheme.colorScheme(for: currentLocationWeather)
        }
        if let weather {
            return AtmosWeatherTheme.colorScheme(for: weather)
        }
        return colorScheme
    }

    private func hasDarkWeatherCanvas(_ weather: WeatherSnapshot) -> Bool {
        AtmosWeatherTheme.isDark(weather)
    }

    private func tabletHero(_ weather: WeatherSnapshot, selectedDay: DailyForecast?) -> some View {
        let dark = hasDarkWeatherCanvas(weather)
        let isToday = selectedDay.map { Calendar.current.isDateInToday(WeatherDateFormatting.day.date(from: $0.date) ?? .distantPast) } ?? true
        let displayCode = selectedDay?.weatherCode ?? weather.current.weatherCode
        return ZStack(alignment: .leading) {
            WeatherBackdrop(isDay: isToday ? weather.current.isDay : true, code: displayCode)
            LinearGradient(
                colors: dark
                    ? [Color.black.opacity(0.20), Color.black.opacity(0.05), Color.black.opacity(0.38)]
                    : [Color.white.opacity(0.08), Color.white.opacity(0.02), Color.black.opacity(0.10)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            Circle()
                .fill((dark ? Color.white : Color.yellow).opacity(0.10))
                .frame(width: 270, height: 270).blur(radius: 35).offset(x: 420, y: -80)
            Image(systemName: WeatherSymbol.symbol(for: displayCode, isDay: isToday ? weather.current.isDay : true))
                .modifier(WeatherConditionSymbolStyle(weatherCode: displayCode))
                .font(.system(size: 210, weight: .ultraLight))
                .opacity(0.12).rotationEffect(.degrees(-8)).offset(x: 480, y: 42)
                .accessibilityHidden(true)

            HStack(alignment: .center, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Text(weather.locationTitle).font(.title2.weight(.semibold)).lineLimit(1)
                        Button { toggleSaved(weather) } label: {
                            Image(systemName: isSaved(weather) ? "star.fill" : "star")
                                .font(.title3).frame(width: 38, height: 38)
                                .glassEffect(.clear.interactive(), in: Circle())
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isSaved(weather) ? "Remove from saved places" : "Save this place")
                    }
                    Text(isToday
                        ? (lastUpdatedAt.map { "Updated \($0.formatted(date: .omitted, time: .shortened))" } ?? "Updating forecast…")
                        : (selectedDay?.date.formattedForecastDate ?? "Daily forecast"))
                        .font(.caption)
                        .foregroundStyle(dark ? Color.white.opacity(0.76) : Color.primary.opacity(0.65))
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        if isToday {
                            Text("\(Int(weather.current.temperature.rounded()))°")
                                .font(.system(size: 104, weight: .light, design: .rounded))
                                .monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                        } else if let selectedDay {
                            Text("\(Int(selectedDay.high.rounded()))° / \(Int(selectedDay.low.rounded()))°")
                                .font(.system(size: 76, weight: .light, design: .rounded))
                                .monospacedDigit().minimumScaleFactor(0.55).lineLimit(1)
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text(WeatherSymbol.description(for: displayCode))
                                .font(.title3.weight(.medium))
                            if isToday {
                                Text("Feels like \(Int(weather.current.feelsLike.rounded()))°")
                                    .font(.subheadline)
                                    .foregroundStyle(dark ? Color.white.opacity(0.82) : Color.primary.opacity(0.72))
                                Text("H: \(Int(weather.current.high.rounded()))°  ·  L: \(Int(weather.current.low.rounded()))°")
                                    .font(.subheadline)
                                    .foregroundStyle(dark ? Color.white.opacity(0.78) : Color.primary.opacity(0.70))
                            } else if let selectedDay {
                                Text("High / Low")
                                    .font(.subheadline)
                                    .foregroundStyle(dark ? Color.white.opacity(0.82) : Color.primary.opacity(0.72))
                                Label("\(selectedDay.precipitationProbability)% chance of \(WeatherSymbol.precipitationName(for: selectedDay.weatherCode).lowercased())",
                                      systemImage: WeatherSymbol.precipitationSymbol(for: selectedDay.weatherCode))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(dark ? Color.white.opacity(0.78) : Color.primary.opacity(0.70))
                                if let amount = selectedDay.precipitationAmount {
                                    Text("\(precipitationLabel(amount)) \(WeatherSymbol.precipitationAmountLabel(for: selectedDay.weatherCode))")
                                        .font(.caption2)
                                        .foregroundStyle(dark ? Color.white.opacity(0.72) : Color.primary.opacity(0.62))
                                }
                            }
                        }
                        .padding(.bottom, 9)
                    }
                }
                Spacer(minLength: 8)
                VStack(spacing: 8) {
                    Image(systemName: WeatherSymbol.symbol(for: displayCode, isDay: isToday ? weather.current.isDay : true))
                        .modifier(WeatherConditionSymbolStyle(weatherCode: displayCode))
                        .font(.system(size: 76, weight: .regular)).accessibilityHidden(true)
                    Text(isToday
                        ? weather.current.windSpeed.formatted(.number.precision(.fractionLength(0))) + (windUnit == .mph ? " mph wind" : " km/h wind")
                        : "Selected day")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(dark ? Color.white.opacity(0.80) : Color.primary.opacity(0.70))
                }
                .frame(minWidth: 150, maxWidth: 205)
            }
            .foregroundStyle(dark ? Color.white : Color.primary)
            .padding(.horizontal, 28).padding(.vertical, 25)
        }
        .frame(maxWidth: .infinity, minHeight: 248, maxHeight: 280)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder((dark ? Color.white : Color.black).opacity(0.10), lineWidth: 0.8)
        }
        .shadow(color: .black.opacity(dark ? 0.18 : 0.07), radius: 18, y: 8)
    }

    private func tabletSidebarForecast(_ weather: WeatherSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                sidebarSectionTitle("10-DAY FORECAST", symbol: "calendar")
                Spacer()
                Text("H / L").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
            }
            ForEach(Array(weather.daily.prefix(10))) { day in
                Button {
                    selectTabletForecastDay(day)
                } label: {
                    tabletSidebarForecastRow(day, selected: selectedTabletForecastDay?.id == day.id)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(day.dayLabel), high \(Int(day.high.rounded())) degrees, low \(Int(day.low.rounded())) degrees")
                .accessibilityAddTraits(selectedTabletForecastDay?.id == day.id ? .isSelected : [])
            }
        }
        .padding(.top, 3)
    }

    private func tabletSidebarForecastRow(_ day: DailyForecast, selected: Bool) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(day.dayLabel == "Today" ? "Today" : String(day.dayLabel.prefix(3)))
                    .font(.subheadline.weight(selected ? .semibold : .medium)).foregroundStyle(.primary)
                Text(WeatherSymbol.description(for: day.weatherCode))
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }.frame(width: 76, alignment: .leading)
            Image(systemName: WeatherSymbol.symbol(for: day.weatherCode))
                .modifier(WeatherConditionSymbolStyle(weatherCode: day.weatherCode))
                .font(.system(size: 21)).frame(width: 27)
            Spacer(minLength: 2)
            VStack(alignment: .trailing, spacing: 2) {
                if day.precipitationProbability > 0 {
                    Label("\(day.precipitationProbability)%",
                          systemImage: WeatherSymbol.precipitationSymbol(for: day.weatherCode))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.cyan)
                }
            }
            .frame(width: 54, alignment: .trailing)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(Int(day.high.rounded()))°").font(.subheadline.weight(.semibold))
                    .monospacedDigit().foregroundStyle(.primary)
                Text("\(Int(day.low.rounded()))°").font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }.frame(width: 34, alignment: .trailing)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(selected
                    ? Color.accentColor.opacity(sidebarColorScheme == .dark ? 0.24 : 0.13)
                    : (sidebarColorScheme == .dark ? Color(red: 0.035, green: 0.055, blue: 0.16) : Color.clear))
        )
        .glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(sidebarColorScheme == .dark ? 0.48 : 0.32), lineWidth: 1.2)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func hero(_ weather: WeatherSnapshot) -> some View {
        VStack(spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(weather.locationTitle)
                        .font(.title2.weight(.semibold))
                        .lineLimit(1)
                    Text(lastUpdatedAt.map { "Updated \($0.formatted(date: .omitted, time: .shortened))" } ?? "Updating forecast…")
                        .font(.caption)
                        .foregroundStyle(hasDarkWeatherCanvas(weather) ? Color.white.opacity(0.78) : Color.primary.opacity(0.68))
                }
                Spacer(minLength: 0)
                Button { toggleSaved(weather) } label: {
                    Image(systemName: isSaved(weather) ? "star.fill" : "star")
                        .font(.title3)
                        .frame(width: 40, height: 40)
                        .glassEffect(.clear.interactive(), in: Circle())
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isSaved(weather) ? "Remove from saved places" : "Save this place")
            }

            VStack(spacing: 2) {
                HStack(spacing: 9) {
                    Image(systemName: WeatherSymbol.symbol(for: weather.current.weatherCode, isDay: weather.current.isDay))
                        .modifier(WeatherConditionSymbolStyle(weatherCode: weather.current.weatherCode))
                        .font(.system(size: 29, weight: .regular))
                        .accessibilityHidden(true)
                    Text(WeatherSymbol.description(for: weather.current.weatherCode))
                        .font(.title2.weight(.medium))
                }
                .padding(.bottom, 1)

                Text("\(Int(weather.current.temperature.rounded()))°")
                    .font(.system(size: 116, weight: .light, design: .rounded))
                    .contentTransition(.numericText())
                    .minimumScaleFactor(0.55)
                    .lineLimit(1)
                    .fixedSize(horizontal: false, vertical: true)
                    .monospacedDigit()

                Text("Feels like \(Int(weather.current.feelsLike.rounded()))°")
                    .font(.title3)
                    .foregroundStyle(hasDarkWeatherCanvas(weather) ? Color.white.opacity(0.82) : Color.primary.opacity(0.78))
                    .padding(.top, 2)

                HStack(spacing: 9) {
                    Text("High \(Int(weather.current.high.rounded()))°")
                    Text("•").foregroundStyle(.secondary)
                    Text("Low \(Int(weather.current.low.rounded()))°")
                }
                .font(.title3)
                .foregroundStyle(hasDarkWeatherCanvas(weather) ? Color.white.opacity(0.82) : Color.primary.opacity(0.78))
                .padding(.top, 1)
            }
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
        }
        .foregroundStyle(hasDarkWeatherCanvas(weather) ? Color.white : Color.primary)
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 6)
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

        return VStack(alignment: .leading, spacing: 13) {
            HStack {
                Label("Weather Brief", systemImage: "sparkles")
                    .font(.headline)
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text(message)
                .font(.body)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 27, style: .continuous))
    }

    private func todayHourlyForecast(_ weather: WeatherSnapshot) -> [HourlyForecast] {
        let now = Date()
        return weather.hourly.filter { hour in
            guard let date = WeatherDateFormatting.hour.date(from: hour.time) else { return false }
            return date >= now
        }
    }

    private func hourlyCard(_ weather: WeatherSnapshot, selectedDay: DailyForecast? = nil) -> some View {
        let selectedHours: [HourlyForecast] = {
            guard let selectedDay else { return Array(todayHourlyForecast(weather).prefix(12)) }
            let dayHours = weather.hourly.filter { $0.time.hasPrefix(selectedDay.date) }
            let isToday = Calendar.current.isDateInToday(WeatherDateFormatting.day.date(from: selectedDay.date) ?? .distantPast)
            let upcoming = isToday
                ? dayHours.filter { hour in
                    guard let date = WeatherDateFormatting.hour.date(from: hour.time) else { return false }
                    return date >= (Calendar.current.dateInterval(of: .hour, for: Date())?.start ?? Date())
                }
                : dayHours
            return Array((upcoming.isEmpty && isToday ? dayHours : upcoming).prefix(12))
        }()
        return NavigationLink {
            HourlyForecastView(weather: weather, temperatureUnit: temperatureUnit)
        } label: {
            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    sectionHeading(selectedDay.map { "Hourly forecast · \($0.dayLabel)" } ?? "Hourly forecast", symbol: "clock")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(selectedHours) { hour in
                            VStack(spacing: 10) {
                                Text("\(Int(hour.temperature.rounded()))°")
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                Image(systemName: WeatherSymbol.symbol(for: hour.weatherCode))
                                    .modifier(WeatherConditionSymbolStyle(weatherCode: hour.weatherCode))
                                    .font(.system(size: 25))
                                    .frame(height: 29)
                                if hour.precipitationProbability > 0 {
                                    Text("\(hour.precipitationProbability)%")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("—")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                                Text(Calendar.current.isDateInToday(WeatherDateFormatting.day.date(from: selectedDay?.date ?? "") ?? .distantPast)
                                     && hour.id == selectedHours.first?.id ? "Now" : hour.hourLabel)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 58)
                            .padding(.vertical, 3)
                        }
                    }
                }
                .contentMargins(.trailing, 2)
            }
            .padding(19)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 27, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 27, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func tabletForecastList(_ weather: WeatherSnapshot) -> some View {
        let days = Array(weather.daily.prefix(10))
        let rangeLow = days.map(\.low).min() ?? 0
        let rangeHigh = days.map(\.high).max() ?? 1
        let totalRange = max(rangeHigh - rangeLow, 1)

        return VStack(alignment: .leading, spacing: 11) {
            sectionHeading("10-day forecast", symbol: "calendar")
                .foregroundStyle(.primary)
            ForEach(days) { day in
                NavigationLink {
                    TenDayForecastView(weather: weather, temperatureUnit: temperatureUnit,
                                       precipitationUnit: precipitationUnit,
                                       initialSelectedDayID: day.id)
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(day.dayLabel == "Today" ? "Today" : day.date.shortWeekday)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Text(WeatherSymbol.description(for: day.weatherCode))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Image(systemName: WeatherSymbol.symbol(for: day.weatherCode))
                            .modifier(WeatherConditionSymbolStyle(weatherCode: day.weatherCode))
                            .font(.system(size: 25))
                            .frame(width: 34, height: 38)
                        Spacer(minLength: 2)
                        VStack(alignment: .trailing, spacing: 5) {
                            HStack(spacing: 7) {
                                if day.precipitationProbability > 0 {
                                    Label("\(day.precipitationProbability)%",
                                          systemImage: WeatherSymbol.precipitationSymbol(for: day.weatherCode))
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(.cyan)
                                }
                                Text("\(Int(day.high.rounded()))° / \(Int(day.low.rounded()))°")
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                            }
                            GeometryReader { proxy in
                                let lower = (day.low - rangeLow) / totalRange
                                let upper = (day.high - rangeLow) / totalRange
                                ZStack(alignment: .leading) {
                                    Capsule().fill(.quaternary)
                                    Capsule()
                                        .fill(LinearGradient(colors: [.cyan, .orange], startPoint: .leading, endPoint: .trailing))
                                        .frame(width: max(5, proxy.size.width * (upper - lower)))
                                        .offset(x: proxy.size.width * lower)
                                }
                            }
                            .frame(width: 92, height: 5)
                        }
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens this day's forecast")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func forecastCard(_ weather: WeatherSnapshot) -> some View {
        let days = Array(weather.daily.prefix(10))
        let rangeLow = days.map(\.low).min() ?? 0
        let rangeHigh = days.map(\.high).max() ?? 1
        let totalRange = max(rangeHigh - rangeLow, 1)

        return NavigationLink {
            TenDayForecastView(weather: weather, temperatureUnit: temperatureUnit,
                               precipitationUnit: precipitationUnit)
        } label: {
            VStack(alignment: .leading, spacing: 16) {
            HStack {
                sectionHeading("10-day forecast", symbol: "calendar")
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(days) { day in
                        VStack(spacing: 11) {
                            Text(day.dayLabel == "Today" ? "TODAY" : String(day.dayLabel.prefix(3)).uppercased())
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Image(systemName: WeatherSymbol.symbol(for: day.weatherCode))
                                .modifier(WeatherConditionSymbolStyle(weatherCode: day.weatherCode))
                                .font(.system(size: 23))
                                .frame(height: 28)
                            if day.precipitationProbability > 0 {
                                Label("\(day.precipitationProbability)%",
                                      systemImage: WeatherSymbol.precipitationSymbol(for: day.weatherCode))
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
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 27, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 27, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var defaultWeatherDetailOrder: [String] {
        ["PRECIPITATION", "WIND", "SUNRISE & SUNSET", "UV INDEX", "HUMIDITY"]
    }

    private var weatherDetailOrder: [String] {
        let saved = (try? JSONDecoder().decode([String].self, from: Data(weatherDetailsOrderJSON.utf8))) ?? []
        let valid = saved.filter { defaultWeatherDetailOrder.contains($0) }
        return valid.count == defaultWeatherDetailOrder.count ? valid : defaultWeatherDetailOrder
    }

    private func saveWeatherDetailOrder(_ order: [String]) {
        guard let data = try? JSONEncoder().encode(order),
              let value = String(data: data, encoding: .utf8) else { return }
        weatherDetailsOrderJSON = value
    }

    private func reorderPlaces(_ sourceID: String, before destinationID: String) {
        guard sourceID != destinationID else { return }
        var places = savedPlaces
        guard let from = places.firstIndex(where: { $0.id == sourceID }),
              let to = places.firstIndex(where: { $0.id == destinationID }) else { return }
        let place = places.remove(at: from)
        places.insert(place, at: to)
        withAnimation(.interactiveSpring(response: 0.32, dampingFraction: 0.82)) { save(places) }
    }

    private func detailsCard(_ weather: WeatherSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading("Weather details", symbol: "square.grid.2x2")
                .foregroundStyle(.primary)
            ForEach(weatherDetailOrder, id: \.self) { title in
                weatherDetailItem(title, weather: weather)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func detailsGrid(_ weather: WeatherSnapshot, columns: Int, titles: [String]? = nil) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeading("Weather details", symbol: "square.grid.2x2")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
                ForEach(titles ?? weatherDetailOrder, id: \.self) { title in
                    weatherDetailItem(title, weather: weather)
                }
            }
        }
    }

    private func weatherDetailItem(_ title: String, weather: WeatherSnapshot) -> some View {
        weatherDetailTile(title, weather: weather)
            .opacity(draggedWeatherDetail == title ? 0 : 1)
            .scaleEffect(draggedWeatherDetail == title ? 0.94 : 1)
            .shadow(color: .black.opacity(draggedWeatherDetail == title ? 0 : 0.08),
                    radius: draggedWeatherDetail == title ? 0 : 8, y: 3)
            .zIndex(draggedWeatherDetail == title ? 1 : 0)
            .onDrag {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                    draggedWeatherDetail = title
                }
                return NSItemProvider(object: title as NSString)
            } preview: {
                weatherDetailTile(title, weather: weather, dragPreview: true)
                    .frame(width: 210, height: 168)
                    .scaleEffect(1.06)
                    .shadow(color: .black.opacity(0.24), radius: 18, y: 10)
            }
            .onDrop(of: [UTType.text], delegate: WeatherDetailReorderDelegate(
                item: title,
                order: Binding(
                    get: { weatherDetailOrder },
                    set: { saveWeatherDetailOrder($0) }
                ),
                draggedItem: $draggedWeatherDetail
            ))
            .animation(.spring(response: 0.32, dampingFraction: 0.78), value: draggedWeatherDetail)
    }

    @ViewBuilder
    private func weatherDetailTile(_ title: String, weather: WeatherSnapshot, dragPreview: Bool = false) -> some View {
        switch title {
        case "PRECIPITATION":
            precipitationDetailTile(title, weather: weather, dragPreview: dragPreview)
        case "WIND":
            detail(title, value: "\(Int(weather.current.windSpeed.rounded())) \(windUnit == .mph ? "mph" : "km/h")", symbol: "wind", note: "Current wind", palette: .peach, weather: weather, dragPreview: dragPreview)
        case "SUNRISE & SUNSET":
            detail(title, value: clockLabel(weather.current.sunrise), symbol: "sunrise.fill",
                note: "Sunset · \(clockLabel(weather.current.sunset))", palette: .lavender, weather: weather, dragPreview: dragPreview)
        case "UV INDEX":
            detail(title, value: String(format: "%.0f", weather.current.uvIndex), symbol: "sun.max.fill", note: uvDescription(weather.current.uvIndex), palette: .lavender, weather: weather, dragPreview: dragPreview)
        case "HUMIDITY":
            detail(title, value: "\(weather.current.humidity)%", symbol: "humidity.fill", note: "Relative humidity", palette: .mint, weather: weather, dragPreview: dragPreview)
        default:
            detail(title, value: clockLabel(weather.current.sunset), symbol: "sunset.fill", note: "Sunset", palette: .blue, weather: weather, dragPreview: dragPreview)
        }
    }

    private func radarCard(_ weather: WeatherSnapshot, isWide: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading("Precipitation radar", symbol: "map").foregroundStyle(.primary)
            RainRadarMap(
                coordinate: CLLocationCoordinate2D(latitude: weather.latitude, longitude: weather.longitude),
                onTap: { showingRadarDetails = true }
            )
            .frame(maxWidth: .infinity)
            .frame(height: isWide ? 390 : 260)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            Text("Tap the map for radar details. Pan and zoom to explore nearby precipitation.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(isWide ? 20 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityHint("Tap the map for radar details. The map can also be panned and zoomed.")
    }

    private func sidebarSectionTitle(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .tracking(0.65)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
    }

    private func metricTitle(_ title: String) -> String {
        switch title {
        case "UV INDEX": "UV index"
        case "SUNRISE & SUNSET": "Sunrise & sunset"
        default: title.capitalized
        }
    }

    @ViewBuilder
    private func detail(_ title: String, value: String, symbol: String, note: String,
                        palette: WeatherTilePalette, weather: WeatherSnapshot, dragPreview: Bool = false) -> some View {
        let tileShape = RoundedRectangle(cornerRadius: 25, style: .continuous)
        Button {
                if !dragPreview { selectedWeatherDetail = title }
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Label {
                        Text(metricTitle(title))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: symbol)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .labelStyle(.titleAndIcon)
                    Spacer(minLength: 8)
                    Text(value)
                        .font(.system(size: 29, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.62)
                        .lineLimit(1)
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText())
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, minHeight: 168, maxHeight: 168, alignment: .leading)
                .overlay { tileShape.fill(palette.tint.opacity(hasDarkWeatherCanvas(weather) ? 0.13 : 0.16)) }
                .glassEffect(.clear.interactive(), in: tileShape)
                .overlay { tileShape.strokeBorder((hasDarkWeatherCanvas(weather) ? Color.white : Color.black).opacity(0.10), lineWidth: 0.8) }
                .contentShape(tileShape)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the detailed \(title.lowercased()) forecast")
    }

    private var settingsView: some View {
        Form {
            if UIDevice.current.userInterfaceIdiom == .pad {
                Section("iPad layout") {
                    Picker("Dashboard layout", selection: $tabletDashboardLayout) {
                        Text("Pixel Weather (default)").tag("pixel")
                        Text("Classic tablet layout").tag("classic")
                    }
                    .pickerStyle(.menu)
                    Text(tabletDashboardLayout == "classic"
                         ? "Shows the earlier two-column forecast and hourly layout, with weather details below."
                         : "Uses the redesigned Pixel-inspired tablet dashboard.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Section("Temperature") {
                Picker("", selection: $temperatureRaw) {
                    ForEach(TemperatureUnit.allCases) { unit in Text(unit.title).tag(unit.rawValue) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .accessibilityLabel("Temperature")
            }
            Section("Wind speed") {
                Picker("", selection: $windRaw) {
                    ForEach(WindUnit.allCases) { unit in Text(unit.title).tag(unit.rawValue) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .accessibilityLabel("Wind speed")
            }
            Section("Precipitation") {
                Picker("", selection: $precipitationRaw) {
                    ForEach(PrecipitationUnit.allCases) { unit in Text(unit.title).tag(unit.rawValue) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .accessibilityLabel("Precipitation")
            }
            Section("About Atmos") {
                LabeledContent("Weather data", value: "Open-Meteo")
                LabeledContent("Radar", value: "RainViewer")
                LabeledContent("Alerts", value: "US National Weather Service")
                LabeledContent("Minimum OS", value: "iOS 26")
            }
        }
        .scrollContentBackground(.hidden)
         .background { AtmosPageBackground(isDark: dashboardColorScheme == .dark, weatherCode: weather?.current.weatherCode ?? 0) }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
    }

    private var attribution: some View {
        Text("Weather data by Open-Meteo")
            .font(.caption2).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity).padding(.top, 4)
    }

    private func sectionHeading(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol).font(.headline)
    }

    private func searchSidebarPlaces(_ query: String) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            sidebarSearchResults = []
            sidebarSearchError = nil
            isSearchingSidebar = false
            return
        }
        isSearchingSidebar = true
        defer { isSearchingSidebar = false }
        do {
            let matches = try await service.searchPlaces(trimmed)
            guard !Task.isCancelled, sidebarSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed else { return }
            sidebarSearchResults = matches
            sidebarSearchError = nil
        } catch {
            guard !Task.isCancelled else { return }
            sidebarSearchError = error.localizedDescription
            sidebarSearchResults = []
        }
    }

    @MainActor
    private func selectCurrentLocation() async {
        if locationManager.authorizationStatus == .denied || locationManager.authorizationStatus == .restricted {
            isFollowingCurrentLocation = false
            errorMessage = "Location access is disabled. Allow access in Settings or choose a city."
            return
        }
        isFollowingCurrentLocation = true
        if let coordinate = locationManager.coordinate {
            await loadWeather(latitude: coordinate.latitude, longitude: coordinate.longitude,
                name: "My Location", isCurrentLocation: true)
        } else {
            locationManager.requestLocation()
        }
    }

    private func selectSavedPlace(_ place: SavedWeatherPlace) async {
        isFollowingCurrentLocation = false
        await loadWeather(latitude: place.latitude, longitude: place.longitude,
            name: place.name, country: place.country)
        navigationResetID = UUID()
    }

    @MainActor
    private func saveSearchPlace(_ place: GeocodingResult) {
        let saved = SavedWeatherPlace(place)
        if !savedPlaces.contains(saved) { save(savedPlaces + [saved]) }
    }

    @MainActor
    private func selectSearchPlace(_ place: GeocodingResult) async {
        isFollowingCurrentLocation = false
        saveSearchPlace(place)
        sidebarSearchQuery = ""
        sidebarSearchResults = []
        isSidebarSearchFocused = false
        if horizontalSizeClass == .compact {
            searchDestination = place
            showingSearchDestination = true
        } else {
            await loadWeather(latitude: place.latitude, longitude: place.longitude,
                name: place.name, country: place.country ?? "")
        }
    }

    private func loadDefaultWeather() async {
        isFollowingCurrentLocation = false
        await loadWeather(latitude: 34.1808, longitude: -118.3090, name: "Burbank", country: "United States")
    }

    private func loadWeather(latitude: Double, longitude: Double, name: String, country: String = "", isCurrentLocation: Bool = false) async {
        isFollowingCurrentLocation = isCurrentLocation
        let requestID = UUID()
        let alertID = UUID()
        let hasMatchingCachedWeather = weather.map {
            abs($0.latitude - latitude) < 0.0001 && abs($0.longitude - longitude) < 0.0001
        } ?? false
        weatherRequestID = requestID
        alertRequestID = alertID
        activeAlerts = []
        alertsErrorMessage = nil
        suppressWeatherBrief = false
        isLoading = true
        defer {
            if weatherRequestID == requestID { isLoading = false }
        }

        // Start the NWS request alongside the forecast request so alerts do not
        // wait for the dashboard to finish rendering before they begin loading.
        let alertTask = Task {
            try await WeatherAlertsService().activeAlerts(latitude: latitude, longitude: longitude)
        }

        do {
            let snapshot = try await service.forecast(
                latitude: latitude, longitude: longitude, placeName: name, country: country,
                temperatureUnit: temperatureUnit, windUnit: windUnit, precipitationUnit: precipitationUnit
            )
            guard weatherRequestID == requestID else {
                alertTask.cancel()
                return
            }

            withAnimation(.smooth(duration: 0.35)) { weather = snapshot }
            lastWeatherLatitude = latitude
            lastWeatherLongitude = longitude
            lastWeatherName = name
            lastWeatherCountry = country
            lastWeatherWasCurrentLocation = isCurrentLocation
            hasCompletedInitialWeatherSelection = true
            if currentLocationIsEnabled,
               let coordinate = locationManager.coordinate,
               abs(coordinate.latitude - latitude) < 0.0001,
               abs(coordinate.longitude - longitude) < 0.0001 {
                currentLocationWeather = snapshot
            }
            lastUpdatedTimestamp = Date.now.timeIntervalSince1970
            WidgetWeatherCache.save(snapshot)
            WidgetCenter.shared.reloadAllTimelines()

            Task {
                do {
                    let fetchedAlerts = try await alertTask.value
                    guard alertRequestID == alertID, weatherRequestID == requestID else { return }
                    activeAlerts = fetchedAlerts
                    alertsErrorMessage = nil
                    let hasPriority = fetchedAlerts.contains {
                        ["extreme", "severe"].contains(($0.severity ?? "").lowercased())
                    }
                    withAnimation(.snappy(duration: 0.25)) { suppressWeatherBrief = hasPriority }
                } catch {
                    guard alertRequestID == alertID, weatherRequestID == requestID else { return }
                    activeAlerts = []
                    alertsErrorMessage = error.localizedDescription
                }
            }
        } catch {
            alertTask.cancel()
            guard weatherRequestID == requestID else { return }
            // Keep a previously loaded forecast visible if a background refresh
            // fails. Only show a blocking error when this location has no usable data.
            if !hasMatchingCachedWeather {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func refreshAlerts(for snapshot: WeatherSnapshot) async {
        let requestID = UUID()
        alertRequestID = requestID
        activeAlerts = []
        alertsErrorMessage = nil
        suppressWeatherBrief = false
        do {
            let fetchedAlerts = try await WeatherAlertsService().activeAlerts(
                latitude: snapshot.latitude, longitude: snapshot.longitude
            )
            guard alertRequestID == requestID,
                  weather?.latitude == snapshot.latitude,
                  weather?.longitude == snapshot.longitude else { return }
            activeAlerts = fetchedAlerts
            let hasPriority = fetchedAlerts.contains {
                ["extreme", "severe"].contains(($0.severity ?? "").lowercased())
            }
            withAnimation(.snappy(duration: 0.25)) { suppressWeatherBrief = hasPriority }
        } catch {
            guard alertRequestID == requestID else { return }
            activeAlerts = []
            alertsErrorMessage = error.localizedDescription
        }
    }

    private func reload(_ snapshot: WeatherSnapshot) async {
        await loadWeather(latitude: snapshot.latitude, longitude: snapshot.longitude, name: snapshot.name,
            country: snapshot.country, isCurrentLocation: isFollowingCurrentLocation)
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
        precipitationUnit.formattedAmount(value)
    }
    private func clockLabel(_ value: String) -> String {
        guard let date = WeatherDateFormatting.hour.date(from: value) else { return "—" }
        return date.formatted(date: .omitted, time: .shortened)
    }
}


private struct WeatherDetailSheet: View {
    let title: String
    let weather: WeatherSnapshot
    let windUnit: WindUnit
    let precipitationUnit: PrecipitationUnit
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    private var displayTitle: String {
        switch title {
        case "UV INDEX": "UV index"
        case "SUNRISE & SUNSET": "Sunrise & sunset"
        default: title.capitalized
        }
    }

    private var value: String {
        return switch title {
        case "UV INDEX": String(format: "%.0f", weather.current.uvIndex)
        case "WIND": "\(Int(weather.current.windSpeed.rounded())) \(windUnit == .mph ? "mph" : "km/h")"
        case "HUMIDITY": "\(weather.current.humidity)%"
        case "PRECIPITATION": precipitationUnit.formattedAmount(snowfallAmount ?? weather.current.precipitation)
        case "SUNRISE & SUNSET": formatTime(weather.current.sunrise)
        default: formatTime(weather.current.sunset)
        }
    }

    private var snowfallAmount: Double? {
        guard let today = weather.daily.first,
              WeatherSymbol.isSnowing(today.weatherCode),
              let amount = today.precipitationAmount else { return nil }
        return amount
    }

    private var symbol: String {
        return switch title {
        case "UV INDEX": "sun.max.fill"
        case "WIND": "wind"
        case "HUMIDITY": "humidity.fill"
        case "PRECIPITATION": snowfallAmount == nil ? "drop.fill" : "snowflake"
        case "SUNRISE & SUNSET": "sunrise.fill"
        default: "sunset.fill"
        }
    }

    private var explanation: String {
        return switch title {
        case "UV INDEX": "The UV index measures the strength of the sun's ultraviolet radiation. \(uvText(weather.current.uvIndex))"
        case "WIND": "Wind speed at your location. Conditions can feel different when gusts are stronger."
        case "HUMIDITY": "Relative humidity shows how much moisture is in the air compared with the maximum it can hold."
        case "PRECIPITATION":
            snowfallAmount == nil
                ? "Current precipitation amount, with the hourly chance shown below."
                : "Snowfall expected through the day, with the hourly chance shown below."
        case "SUNRISE & SUNSET": "Sunrise and sunset times for your current location."
        default: "The time the sun sets below the horizon at your current location."
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: symbol)
                            .font(.system(size: 34, weight: .medium))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(.primary)
                        Text(value)
                            .font(.system(size: 62, weight: .light, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text(explanation)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(22)
                    .background {
                        if colorScheme == .light {
                            RoundedRectangle(cornerRadius: 28, style: .continuous)
                                .fill(LinearGradient(colors: detailPalette(title), startPoint: .topLeading, endPoint: .bottomTrailing))
                        }
                    }
                    .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 28, style: .continuous))

                    if title == "SUNRISE & SUNSET" {
                        HStack(spacing: 14) {
                            timePill("Sunrise", time: formatTime(weather.current.sunrise), symbol: "sunrise.fill")
                            timePill("Sunset", time: formatTime(weather.current.sunset), symbol: "sunset.fill")
                        }
                    } else if title == "PRECIPITATION" {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Hourly forecast").font(.headline)
                            let precipitationHours = Array(weather.hourly.filter {
                                guard let date = WeatherDateFormatting.hour.date(from: $0.time) else { return false }
                                return date >= Date()
                            }.prefix(12))
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(alignment: .top, spacing: 15) {
                                    ForEach(Array(precipitationHours.prefix(12))) { hour in
                                        VStack(spacing: 8) {
                                            Text(hour.id == precipitationHours.first?.id ? "NOW" : hour.hourLabel)
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(.secondary)
                                            Image(systemName: WeatherSymbol.symbol(for: hour.weatherCode))
                                                .modifier(WeatherConditionSymbolStyle(weatherCode: hour.weatherCode))
                                                .font(.system(size: 21))
                                            Text("\(hour.precipitationProbability)%")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(.cyan)
                                        }
                                        .frame(width: 48)
                                    }
                                }
                            }
                            Text("Chance of precipitation").font(.subheadline.weight(.medium))
                            Chart {
                                ForEach(Array(precipitationHours.enumerated()), id: \.offset) { point in
                                    BarMark(x: .value("Hour", point.offset),
                                            y: .value("Chance", point.element.precipitationProbability))
                                        .foregroundStyle(.cyan.gradient)
                                        .cornerRadius(5)
                                }
                            }
                            .chartYScale(domain: 0...100)
                            .chartYAxis { AxisMarks(position: .leading, values: [0, 50, 100]) }
                            .chartXAxis {
                                AxisMarks(values: Array(stride(from: 0, to: precipitationHours.count, by: 6))) { value in
                                    AxisValueLabel {
                                        if let index = value.as(Int.self) {
                                            Text(precipitationHours.dropFirst(index).first?.hourLabel ?? "")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                            .chartPlotStyle { plot in plot.padding(.bottom, 8) }
                            .frame(height: 190)
                        }
                        .padding(18)
                        .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    } else if title == "UV INDEX" {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("UV exposure level").font(.headline)
                            ProgressView(value: min(weather.current.uvIndex, 11), total: 11)
                                .tint(weather.current.uvIndex >= 6 ? .orange : .green)
                                .scaleEffect(x: 1, y: 1.7, anchor: .center)
                                .padding(.vertical, 6)
                            HStack {
                                Text("Low")
                                Spacer()
                                Text("Moderate")
                                Spacer()
                                Text("High")
                                Spacer()
                                Text("Extreme")
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                        .padding(18)
                        .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    } else if title == "HUMIDITY" {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Relative humidity").font(.headline)
                            ProgressView(value: Double(weather.current.humidity), total: 100)
                                .tint(.cyan)
                                .scaleEffect(x: 1, y: 1.7, anchor: .center)
                                .padding(.vertical, 6)
                            HStack {
                                Text("Dry air")
                                Spacer()
                                Text("Humid air")
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                        .padding(18)
                        .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    } else if title == "WIND" {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Wind speed").font(.headline)
                            ProgressView(value: min(weather.current.windSpeed, 40), total: 40)
                                .tint(.teal)
                                .scaleEffect(x: 1, y: 1.7, anchor: .center)
                                .padding(.vertical, 6)
                            HStack {
                                Text("Calm")
                                Spacer()
                                Text("Breezy")
                                Spacer()
                                Text("Strong")
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                        .padding(18)
                        .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("About \(title.capitalized)").font(.headline)
                        Text("Weather conditions are updated with the latest forecast available for \(weather.locationTitle).")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)
                }
                .padding(18)
            }
            .background {
                if colorScheme == .dark {
                    LinearGradient(colors: [
                        Color(red: 0.025, green: 0.04, blue: 0.13),
                        Color(red: 0.055, green: 0.075, blue: 0.22)
                    ], startPoint: .top, endPoint: .bottom)
                }
            }
            .background { AtmosPageBackground(isDark: AtmosWeatherTheme.isDark(weather), weatherCode: weather.current.weatherCode) }
            .environment(\.colorScheme, AtmosWeatherTheme.colorScheme(for: weather))
            .navigationTitle(displayTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(.clear)
    }

    private func timePill(_ label: String, time: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(label, systemImage: symbol).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(time).font(.title2.weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func formatTime(_ value: String) -> String {
        guard let date = WeatherDateFormatting.hour.date(from: value) else { return "—" }
        return date.formatted(date: .omitted, time: .shortened)
    }

    private func uvText(_ uv: Double) -> String {
        switch uv { case ..<3: "Low risk."; case ..<6: "Moderate risk; sun protection is recommended."; case ..<8: "High risk; seek shade and use protection."; default: "Very high risk; minimize direct sun exposure." }
    }
}

private func detailPalette(_ title: String) -> [Color] {
    return switch title {
    case "PRECIPITATION", "WIND": [Color.orange.opacity(0.20), Color.yellow.opacity(0.12)]
    case "SUNRISE & SUNSET": [Color.purple.opacity(0.17), Color.pink.opacity(0.10)]
    case "UV INDEX": [Color.purple.opacity(0.18), Color.indigo.opacity(0.10)]
    case "HUMIDITY": [Color.mint.opacity(0.22), Color.cyan.opacity(0.10)]
    default: [Color.blue.opacity(0.18), Color.indigo.opacity(0.10)]
    }
}

private enum WeatherTilePalette {
    case peach, lavender, mint, blue

    var tint: Color {
        switch self {
        case .peach: .orange
        case .lavender: .purple
        case .mint: .mint
        case .blue: .blue
        }
    }
}

private enum WeatherTileShapeKind { case rounded, circle, scalloped }

private struct WeatherTileShape: Shape {
    let kind: WeatherTileShapeKind
    func path(in rect: CGRect) -> Path {
        return switch kind {
        case .rounded:
            RoundedRectangle(cornerRadius: 25, style: .continuous).path(in: rect)
        case .circle:
            Circle().path(in: rect)
        case .scalloped:
            ScallopedWeatherShape().path(in: rect)
        }
    }
}

private struct ScallopedWeatherShape: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) * 0.48
        var path = Path()
        for step in 0...120 {
            let angle = Double(step) / 120 * .pi * 2 - .pi / 2
            let wave = CGFloat(1 + 0.045 * cos(12 * angle))
            let point = CGPoint(x: center.x + CGFloat(cos(angle)) * radius * wave,
                                y: center.y + CGFloat(sin(angle)) * radius * wave)
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

private struct WeatherDetailReorderDelegate: DropDelegate {
    let item: String
    @Binding var order: [String]
    @Binding var draggedItem: String?
    func dropEntered(info: DropInfo) {
        guard let draggedItem, draggedItem != item,
              let from = order.firstIndex(of: draggedItem),
              let target = order.firstIndex(of: item) else { return }
        // Move on hover, adjusting the insertion index after removal. This
        // produces immediate slot-preview reflow rather than waiting for drop.
        var updated = order
        updated.remove(at: from)
        let insertion = from < target ? target - 1 : target
        updated.insert(draggedItem, at: max(0, min(insertion, updated.count)))
        guard updated != order else { return }
        withAnimation(.interactiveSpring(response: 0.30, dampingFraction: 0.80)) {
            order = updated
        }
    }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool {
        // Keep the reordered array, then reveal the item in its new slot.
        draggedItem = nil
        return true
    }
    func dropExited(info: DropInfo) { }
}
private struct SavedPlaceReorderDelegate: DropDelegate {
    let itemID: String
    @Binding var places: [SavedWeatherPlace]
    @Binding var draggedPlaceID: String?
    func dropEntered(info: DropInfo) {
        guard let draggedPlaceID, draggedPlaceID != itemID,
              let from = places.firstIndex(where: { $0.id == draggedPlaceID }),
              let target = places.firstIndex(where: { $0.id == itemID }) else { return }
        var updated = places
        let moving = updated.remove(at: from)
        let insertion = from < target ? target - 1 : target
        updated.insert(moving, at: max(0, min(insertion, updated.count)))
        guard updated != places else { return }
        withAnimation(.interactiveSpring(response: 0.30, dampingFraction: 0.80)) {
            places = updated
        }
    }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool {
        // Keep the reordered array, then reveal the item in its new slot.
        draggedPlaceID = nil
        return true
    }
}

private struct DragReorderCleanupDelegate: DropDelegate {
    @Binding var weatherDetail: String?
    @Binding var savedPlace: String?

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
            weatherDetail = nil
            savedPlace = nil
        }
        return true
    }
}

private struct SavedPlaceDropPlaceholder: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(.quaternary.opacity(0.16))
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.20),
                        style: StrokeStyle(lineWidth: 1.2, dash: [7, 6]))
            }
            .frame(maxWidth: .infinity, minHeight: 76, maxHeight: 76)
    }
}

private struct SavedPlaceDragPreview: View {
    let place: SavedWeatherPlace

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "mappin.and.ellipse")
                .font(.title2)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(place.name).font(.headline)
                Text(place.country.isEmpty ? "Saved location" : place.country)
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
        }
        .padding(16)
        .frame(width: 280, alignment: .leading)
        .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct SidebarPlaceButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(8)
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(isSelected ? Color.primary.opacity(0.09) : Color.clear)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(isSelected ? Color.primary.opacity(0.08) : Color.clear, lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .opacity(configuration.isPressed ? 0.72 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

private struct WeatherAlertStatus: View {
    let latitude: Double
    let longitude: Double
    @State private var alert: WeatherAlert?
    private let service = WeatherAlertsService()

    var body: some View {
        Group {
            if let alert {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption2)
                    Text("\(alert.severity?.capitalized ?? "Weather") warning · \(alert.event)")
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                }
                .foregroundStyle(.red)
            }
        }
        .task(id: "\\(latitude),\\(longitude)") {
            await loadAlert()
        }
    }

    @MainActor
    private func loadAlert() async {
        do {
            let values = try await service.activeAlerts(latitude: latitude, longitude: longitude)
            alert = values.sorted {
                severityRank($0.severity) > severityRank($1.severity)
            }.first
        } catch {
            alert = nil
        }
    }

    private func severityRank(_ severity: String?) -> Int {
        switch severity?.lowercased() {
        case "extreme": 4
        case "severe": 3
        case "moderate": 2
        case "minor": 1
        default: 0
        }
    }
}

private struct SavedCityRow: View {
    let place: SavedWeatherPlace
    let temperatureUnit: TemperatureUnit
    let windUnit: WindUnit
    let precipitationUnit: PrecipitationUnit
    @State private var snapshot: WeatherSnapshot?
    @State private var failed = false
    @State private var failureReason = "Forecast unavailable"
    private let service = WeatherService()

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: snapshot.map { WeatherSymbol.symbol(for: $0.current.weatherCode, isDay: $0.current.isDay) } ?? "cloud.sun.fill")
                .modifier(WeatherConditionSymbolStyle(weatherCode: snapshot?.current.weatherCode ?? 2))
                .font(.system(size: 29))
                .frame(width: 40, height: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(place.name).font(.headline).foregroundStyle(.primary).lineLimit(1)
                Text(snapshot.map { WeatherSymbol.description(for: $0.current.weatherCode) } ??
                     (failed ? failureReason : place.country.isEmpty ? "Saved location" : place.country))
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                if let snapshot {
                    Text("H: \(Int(snapshot.current.high.rounded()))°  L: \(Int(snapshot.current.low.rounded()))°")
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    WeatherAlertStatus(latitude: snapshot.latitude, longitude: snapshot.longitude)
                }
            }
            Spacer(minLength: 4)
            if let snapshot {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(Int(snapshot.current.temperature.rounded()))\(temperatureUnit.symbol)")
                        .font(.system(size: 27, weight: .regular, design: .rounded))
                        .monospacedDigit().foregroundStyle(.primary)
                }
            } else if failed {
                Image(systemName: "wifi.slash").foregroundStyle(.tertiary)
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .task(id: "\(place.id)-\(temperatureUnit.rawValue)-\(windUnit.rawValue)-\(precipitationUnit.rawValue)") {
            do {
                snapshot = try await service.forecast(latitude: place.latitude, longitude: place.longitude,
                    placeName: place.name, country: place.country, temperatureUnit: temperatureUnit,
                    windUnit: windUnit, precipitationUnit: precipitationUnit)
                failed = false
                failureReason = "Forecast unavailable"
            } catch {
                failed = true
                failureReason = error.localizedDescription
            }
        }
    }
}

private struct AlertsListView: View {
    let weather: WeatherSnapshot
    let alerts: [WeatherAlert]
    let errorMessage: String?
    var onPriorityAlertChange: (Bool) -> Void = { _ in }
    var onRefresh: () async -> Void = {}

    private var hasPriorityAlert: Bool {
        alerts.contains { ["extreme", "severe"].contains(($0.severity ?? "").lowercased()) }
    }

    var body: some View {
        Group {
            if !alerts.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(alerts) { alert in
                        NavigationLink {
                            AlertDetailView(alert: alert, weather: weather)
                        } label: {
                            HStack(alignment: .center, spacing: 12) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.title3)
                                    .foregroundStyle(severityColor(for: alert))
                                    .frame(width: 28)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(alert.event)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(severityColor(for: alert))
                                        .lineLimit(1)
                                    Text(alert.headline ?? alert.description ?? "Active weather alert")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                severityColor(for: alert).opacity(AtmosWeatherTheme.isDark(weather) ? 0.24 : 0.13),
                                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .strokeBorder(severityColor(for: alert).opacity(0.22), lineWidth: 0.8)
                            }
                            .glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens alert details and official safety instructions")
                    }
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            } else if let errorMessage {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Weather alerts unavailable").font(.subheadline.weight(.semibold))
                        Text(errorMessage).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer(minLength: 4)
                    Button("Retry") { Task { await onRefresh() } }.font(.subheadline.weight(.semibold))
                }
                .padding(14)
                .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            // Pixel Weather keeps the dashboard clean when there are no alerts.
        }
        .onChange(of: hasPriorityAlert, initial: true) { _, value in
            onPriorityAlertChange(value)
        }
        .refreshable { await onRefresh() }
    }

    private func severityColor(for alert: WeatherAlert) -> Color {
        switch alert.severity?.lowercased() {
        case "extreme", "severe": .red
        case "moderate": .orange
        case "minor": .yellow
        default: .secondary
        }
    }
}
private struct AlertDetailView: View {
    let alert: WeatherAlert
    let weather: WeatherSnapshot

    private var severityColor: Color {
        switch alert.severity?.lowercased() {
        case "extreme": .red
        case "severe": .orange
        case "moderate": .yellow
        case "minor": .green
        default: .secondary
        }
    }

    private func formattedDate(_ value: String?) -> String? {
        guard let value else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var date = formatter.date(from: value)
        if date == nil {
            formatter.formatOptions = [.withInternetDateTime]
            date = formatter.date(from: value)
        }
        guard let date else { return nil }
        return date.formatted(date: .complete, time: .shortened)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text((alert.severity ?? "Weather").uppercased() + " ALERT")
                            .tracking(0.7)
                            .font(.caption.weight(.bold))
                        Spacer()
                        Text(alert.urgency ?? "Active")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .glassEffect(.clear, in: Capsule())
                    }
                    .foregroundStyle(severityColor)
                    Text(alert.event).font(.title2.weight(.bold)).foregroundStyle(.primary)
                    if let headline = alert.headline, headline != alert.event {
                        Text(headline).font(.subheadline).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 16) {
                        if let effective = formattedDate(alert.effective) {
                            Label { Text("Starts\\n\\(effective)") } icon: { Image(systemName: "clock") }
                        }
                        if let expires = formattedDate(alert.expires) {
                            Label { Text("Ends\\n\\(expires)") } icon: { Image(systemName: "calendar") }
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(severityColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 24, style: .continuous))

                if let description = alert.description, !description.isEmpty {
                    VStack(alignment: .leading, spacing: 9) {
                        Label("What is happening", systemImage: "text.alignleft").font(.headline)
                        Text(description).font(.subheadline).textSelection(.enabled)
                    }
                    .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                    .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }

                if let instruction = alert.instruction, !instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 9) {
                        Label("Official safety instructions", systemImage: "shield.lefthalf.filled")
                            .font(.headline).foregroundStyle(severityColor)
                        Text(instruction).font(.subheadline).textSelection(.enabled)
                    }
                    .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                    .background(severityColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Stay informed", systemImage: "info.circle").font(.headline)
                        Text("No specific instructions were included in this alert. Monitor updates from your local National Weather Service office and follow guidance from local emergency management.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                    .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }

                Text("Alert information provided by the U.S. National Weather Service. Conditions and instructions may change; check official updates.")
                    .font(.caption2).foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(18)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background { AtmosPageBackground(isDark: AtmosWeatherTheme.isDark(weather)) }
        .environment(\.colorScheme, AtmosWeatherTheme.colorScheme(for: weather))
        .navigationTitle("Alert details")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SidebarSearchPresentation: ViewModifier {
    let isEnabled: Bool
    @Binding var query: String

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content.searchable(text: $query, placement: .sidebar, prompt: "Search places")
                .autocorrectionDisabled()
                .textInputAutocapitalization(.words)
        } else {
            content
        }
    }
}

private struct SearchPlaceRow: View {
    let place: GeocodingResult

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "mappin.and.ellipse")
                .font(.system(size: 27)).foregroundStyle(.secondary).frame(width: 40, height: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(place.name).font(.headline).foregroundStyle(.primary).lineLimit(1)
                Text(place.subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
        }
        .padding(.horizontal, 13).padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct PlaceSwitcherSheet: View {
    let currentLocation: WeatherSnapshot?
    let savedPlaces: [SavedWeatherPlace]
    let temperatureUnit: TemperatureUnit
    let windUnit: WindUnit
    let precipitationUnit: PrecipitationUnit
    let fallbackColorScheme: ColorScheme
    let onSelectCurrent: () async -> Void
    let onSelectSaved: (SavedWeatherPlace) async -> Void
    let onAddPlace: (GeocodingResult) async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showingAddLocationSearch = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 12) {
                    Text("CURRENT LOCATION").font(.caption.weight(.semibold)).tracking(0.65)
                        .foregroundStyle(.secondary).padding(.horizontal, 5).padding(.top, 8)
                    Button {
                        Task { await onSelectCurrent(); dismiss() }
                    } label: {
                        if let currentLocation {
                            SavedCityRow(
                                place: SavedWeatherPlace(name: currentLocation.name, country: currentLocation.country,
                                    latitude: currentLocation.latitude, longitude: currentLocation.longitude),
                                temperatureUnit: temperatureUnit, windUnit: windUnit,
                                precipitationUnit: precipitationUnit
                            )
                        } else {
                            HStack(spacing: 12) {
                                Image(systemName: "location.fill").font(.title2).frame(width: 40)
                                Text("Use current location").font(.headline)
                                Spacer()
                                Image(systemName: "location.circle").font(.title2).foregroundStyle(.secondary)
                            }
                            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                            .glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        }
                    }.buttonStyle(.plain)

                    Text("SAVED LOCATIONS").font(.caption.weight(.semibold)).tracking(0.65)
                        .foregroundStyle(.secondary).padding(.horizontal, 5).padding(.top, 8)
                    if savedPlaces.isEmpty {
                        ContentUnavailableView("No saved locations", systemImage: "mappin.and.ellipse",
                            description: Text("Search for a city to add it here.")).frame(minHeight: 150)
                    } else {
                        ForEach(savedPlaces) { place in
                            Button { Task { await onSelectSaved(place); dismiss() } } label: {
                                SavedCityRow(place: place, temperatureUnit: temperatureUnit,
                                    windUnit: windUnit, precipitationUnit: precipitationUnit)
                            }.buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 28)
                .frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            .background { AtmosPageBackground(isDark: currentLocation.map { AtmosWeatherTheme.isDark($0) } ?? (fallbackColorScheme == .dark), weatherCode: currentLocation?.current.weatherCode ?? 0) }
            .navigationTitle("Choose a location").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .safeAreaInset(edge: .bottom, alignment: .trailing, spacing: 0) {
                Button { showingAddLocationSearch = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 58, height: 58)
                        .glassEffect(.clear.interactive(), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add a saved location")
                .padding(.trailing, 22)
                .padding(.bottom, 14)
            }
        }
        .environment(\.colorScheme, currentLocation.map { AtmosWeatherTheme.colorScheme(for: $0) } ?? fallbackColorScheme)
        .sheet(isPresented: $showingAddLocationSearch) {
            CitySearchSheet(
                weather: currentLocation,
                fallbackColorScheme: fallbackColorScheme,
                onSelect: onAddPlace,
                onAdd: onAddPlace
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
    }
}

private struct CitySearchSheet: View {
    let weather: WeatherSnapshot?
    let fallbackColorScheme: ColorScheme
    let onSelect: (GeocodingResult) async -> Void
    let onAdd: (GeocodingResult) async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [GeocodingResult] = []
    @State private var isSearching = false
    @State private var errorMessage: String?
    private let service = WeatherService()

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if query.isEmpty {
                        ContentUnavailableView("Search for a city", systemImage: "magnifyingglass",
                            description: Text("Find a place by city, region, or ZIP code."))
                            .frame(maxWidth: .infinity, minHeight: 220)
                    } else if isSearching {
                        ProgressView("Finding places…")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 32)
                    } else if let errorMessage {
                        ContentUnavailableView(errorMessage, systemImage: "location.slash")
                            .frame(maxWidth: .infinity, minHeight: 180)
                    } else if results.isEmpty {
                        ContentUnavailableView("No places found", systemImage: "map",
                            description: Text("Try another city or ZIP code."))
                            .frame(maxWidth: .infinity, minHeight: 180)
                    }

                    if !results.isEmpty {
                        Text("PLACES")
                            .font(.caption.weight(.semibold))
                            .tracking(0.65)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.top, 8)
                        ForEach(results) { place in
                            HStack(spacing: 8) {
                                Button {
                                    Task {
                                        dismiss()
                                        await onSelect(place)
                                    }
                                } label: {
                                    SearchPlaceRow(place: place)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    Task {
                                        await onAdd(place)
                                        dismiss()
                                    }
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.title2)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 48, height: 64)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Add \(place.name) to saved locations")
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 28)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .background {
                LinearGradient(
                    colors: searchColorScheme == .dark
                        ? [Color(red: 0.025, green: 0.035, blue: 0.12), Color(red: 0.055, green: 0.075, blue: 0.22)]
                        : [Color(red: 0.80, green: 0.88, blue: 0.97), Color(red: 0.91, green: 0.94, blue: 0.99)],
                    startPoint: .top, endPoint: .bottom
                )
                .ignoresSafeArea(.container, edges: .all)
            }
            .scrollContentBackground(.hidden)
            .toolbarBackground(.hidden, for: .navigationBar)
            .environment(\.colorScheme, searchColorScheme)
            .navigationTitle("Search places")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search city or ZIP code")
            .autocorrectionDisabled()
            .textInputAutocapitalization(.words)
            .onChange(of: query) { _, value in
                Task { await search(value) }
            }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Cancel") { dismiss() } } }
        }
    }

    private var searchColorScheme: ColorScheme {
        weather.map { AtmosWeatherTheme.colorScheme(for: $0) } ?? fallbackColorScheme
    }

    private func search(_ value: String) async {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { results = []; errorMessage = nil; return }
        isSearching = true
        defer { isSearching = false }
        do { results = try await service.searchPlaces(trimmed); errorMessage = nil }
        catch { errorMessage = error.localizedDescription }
    }
}

private struct WeatherBackdrop: View {
    let isDay: Bool
    let code: Int
    private var colors: [Color] {
        if code >= 95 { return [Color(red: 0.16, green: 0.20, blue: 0.38), Color(red: 0.10, green: 0.12, blue: 0.25)] }
        if !isDay { return [Color(red: 0.10, green: 0.16, blue: 0.34), Color(red: 0.04, green: 0.08, blue: 0.19)] }
        if (51...67).contains(code) || (80...82).contains(code) {
            return [Color(red: 0.53, green: 0.59, blue: 0.66),
                    Color(red: 0.65, green: 0.69, blue: 0.74),
                    Color(red: 0.76, green: 0.78, blue: 0.81)]
        }
        if code >= 71 && code <= 77 {
            return [Color(red: 0.72, green: 0.79, blue: 0.85), Color(red: 0.84, green: 0.88, blue: 0.92)]
        }
        return [Color(red: 0.72, green: 0.88, blue: 0.95), Color(red: 0.83, green: 0.93, blue: 0.97), Color(red: 0.91, green: 0.96, blue: 0.98)]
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
            .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}
