import SwiftUI
import Charts

/// Shared atmospheric canvas for secondary pages, tuned separately for light and dark appearance.
enum AtmosWeatherTheme {
    static func isDark(_ weather: WeatherSnapshot) -> Bool {
        weather.current.weatherCode >= 95 || !weather.current.isDay
    }

    static func colorScheme(for weather: WeatherSnapshot) -> ColorScheme {
        isDark(weather) ? .dark : .light
    }
}

struct AtmosPageBackground: View {
    let isDark: Bool
    var weatherCode: Int = 0

    var body: some View {
        Group {
            if isDark {
                LinearGradient(
                    stops: [
                        .init(color: Color(red: 0.055, green: 0.10, blue: 0.25), location: 0),
                        .init(color: Color(red: 0.075, green: 0.13, blue: 0.32), location: 0.48),
                        .init(color: Color(red: 0.025, green: 0.045, blue: 0.13), location: 1)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else if (51...67).contains(weatherCode) || (80...82).contains(weatherCode) {
                LinearGradient(
                    stops: [
                        .init(color: Color(red: 0.55, green: 0.60, blue: 0.67), location: 0),
                        .init(color: Color(red: 0.66, green: 0.70, blue: 0.76), location: 0.48),
                        .init(color: Color(red: 0.76, green: 0.78, blue: 0.82), location: 1)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                LinearGradient(
                    stops: [
                        .init(color: Color(red: 0.78, green: 0.88, blue: 0.98), location: 0),
                        .init(color: Color(red: 0.88, green: 0.92, blue: 0.99), location: 0.48),
                        .init(color: Color(red: 0.91, green: 0.94, blue: 0.99), location: 1)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .overlay(alignment: .topTrailing) {
            Circle()
                .fill((isDark ? Color.cyan : Color.blue).opacity(isDark ? 0.10 : 0.08))
                .frame(width: 280, height: 280)
                .blur(radius: 85)
                .offset(x: 100, y: -120)
                .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }
}
import MapKit

struct HourlyForecastView: View {
    let weather: WeatherSnapshot
    let temperatureUnit: TemperatureUnit
    @State private var selectedHourID: HourlyForecast.ID?

    private var hours: [HourlyForecast] {
        let currentHour = Calendar.current.dateInterval(of: .hour, for: Date())?.start ?? Date()
        let upcoming = weather.hourly.filter { hour in
            guard let date = WeatherDateFormatting.hour.date(from: hour.time) else { return false }
            return date >= currentHour
        }
        return Array((upcoming.isEmpty ? weather.hourly : upcoming).prefix(12))
    }
    private var selected: HourlyForecast? {
        hours.first { $0.id == selectedHourID } ?? hours.first
    }

    private var temperatureAxisIndices: [Int] {
        Array(stride(from: 0, to: hours.count, by: 8))
    }

    private var precipitationChart: some View {
        Chart {
            ForEach(hours) { hour in
                precipitationMark(for: hour)
            }
        }
        .chartYScale(domain: 0...100)
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 25, 50, 75, 100]) { axisValue in
                AxisValueLabel {
                    if let amount = axisValue.as(Int.self) {
                        Text("\(amount)%")
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: hours.enumerated().compactMap { index, hour in
                index.isMultiple(of: 6) ? hour.id : nil
            }) { value in
                AxisValueLabel {
                    if let time = value.as(String.self),
                       let hour = hours.first(where: { $0.id == time }) {
                        Text(hour.hourLabel).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .chartPlotStyle { plot in plot.padding(.bottom, 8) }
        .frame(height: 195)
    }

    private func precipitationMark(for hour: HourlyForecast) -> some ChartContent {
        let barColor: Color = hour.precipitationProbability >= 50 ? .blue : .cyan
        return BarMark(
            x: .value("Time", hour.id),
            y: .value("Chance", hour.precipitationProbability),
            width: .ratio(0.72)
        )
        .foregroundStyle(barColor)
        .cornerRadius(4)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let selected {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(selected.hourLabel)
                            .font(.headline)
                            .foregroundStyle(.secondary)
                        HStack(alignment: .center, spacing: 14) {
                            Image(systemName: WeatherSymbol.symbol(for: selected.weatherCode))
                                .modifier(WeatherConditionSymbolStyle(weatherCode: selected.weatherCode))
                                .font(.system(size: 54))
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(Int(selected.temperature.rounded()))\(temperatureUnit.symbol)")
                                    .font(.system(size: 54, weight: .light, design: .rounded))
                                    .monospacedDigit()
                                Text(WeatherSymbol.description(for: selected.weatherCode))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(spacing: 5) {
                                Image(systemName: "drop.fill").foregroundStyle(.cyan)
                                Text("\(selected.precipitationProbability)%")
                                    .font(.title3.weight(.semibold))
                                    .monospacedDigit()
                                Text("Rain")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        HStack(spacing: 8) {
                            Label("Feels like forecast", systemImage: "thermometer.medium")
                            Spacer()
                            Text("Hourly conditions")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 14) {
                    Text("Temperature")
                        .font(.title3.weight(.semibold))
                    Chart {
                        ForEach(hours.indices, id: \.self) { index in
                            let hour = hours[index]
                            AreaMark(x: .value("Hour index", index), y: .value("Temperature", hour.temperature))
                                .foregroundStyle(LinearGradient(colors: [.orange.opacity(0.25), .orange.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                                .interpolationMethod(.catmullRom)
                            LineMark(x: .value("Hour index", index), y: .value("Temperature", hour.temperature))
                                .foregroundStyle(.orange)
                                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                                .interpolationMethod(.catmullRom)
                            if hour.id == selected?.id {
                                RuleMark(x: .value("Selected hour", index))
                                    .foregroundStyle(.secondary.opacity(0.5))
                            }
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: temperatureAxisIndices) { axisValue in
                            AxisValueLabel {
                                if let index = axisValue.as(Int.self), hours.indices.contains(index) {
                                    Text(hours[index].hourLabel)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) }
                    .frame(height: 190)
                }
                .padding(18)
                .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 26, style: .continuous))

                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Chance of precipitation")
                            .font(.title3.weight(.semibold))
                        Spacer()
                        Text("Next 48 hours")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    precipitationChart
                    HStack {
                        Label("Rain probability by hour", systemImage: "drop.fill")
                        Spacer()
                        Text("Tap an hour below")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(18)
                .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 26, style: .continuous))

                VStack(alignment: .leading, spacing: 12) {
                    Text("Hourly timeline")
                        .font(.title3.weight(.semibold))
                    LazyVStack(spacing: 0) {
                        ForEach(hours) { hour in
                            Button {
                                withAnimation(.snappy(duration: 0.25)) { selectedHourID = hour.id }
                            } label: {
                                HStack(spacing: 13) {
                                    Text(hour.hourLabel)
                                        .font(.subheadline.weight(.medium))
                                        .frame(width: 72, alignment: .leading)
                                    Image(systemName: WeatherSymbol.symbol(for: hour.weatherCode))
                                        .modifier(WeatherConditionSymbolStyle(weatherCode: hour.weatherCode))
                                        .font(.title3)
                                        .frame(width: 30)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(WeatherSymbol.description(for: hour.weatherCode))
                                            .font(.subheadline)
                                        Text("\(hour.precipitationProbability)% chance of rain")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text("\(Int(hour.temperature.rounded()))\(temperatureUnit.symbol)")
                                        .font(.title3.weight(.semibold))
                                        .monospacedDigit()
                                }
                                .padding(.vertical, 11)
                                .padding(.horizontal, 10)
                                .background(selectedHourID == hour.id ? Color.cyan.opacity(0.13) : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if hour.id != hours.last?.id { Divider().opacity(0.45) }
                        }
                    }
                }
                .padding(18)
                .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
            .padding(18)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .background { AtmosPageBackground(isDark: AtmosWeatherTheme.isDark(weather)) }
        .environment(\.colorScheme, AtmosWeatherTheme.colorScheme(for: weather))
        .navigationTitle("Hourly forecast")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct TenDayForecastView: View {
    let weather: WeatherSnapshot
    let temperatureUnit: TemperatureUnit
    let precipitationUnit: PrecipitationUnit
    var initialSelectedDayID: DailyForecast.ID? = nil
    @State private var selectedDayID: DailyForecast.ID?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(weather: WeatherSnapshot, temperatureUnit: TemperatureUnit, precipitationUnit: PrecipitationUnit,
         initialSelectedDayID: DailyForecast.ID? = nil) {
        self.weather = weather
        self.temperatureUnit = temperatureUnit
        self.precipitationUnit = precipitationUnit
        self.initialSelectedDayID = initialSelectedDayID
        _selectedDayID = State(initialValue: initialSelectedDayID ?? weather.daily.first?.id)
    }

    private var selectedDay: DailyForecast? {
        weather.daily.first { $0.id == selectedDayID } ?? weather.daily.first
    }
    private var selectedHours: [HourlyForecast] {
        guard let selectedDay else { return [] }
        let dayHours = weather.hourly.filter { $0.time.hasPrefix(selectedDay.date) }
        let today = Calendar.current.isDateInToday(WeatherDateFormatting.day.date(from: selectedDay.date) ?? .distantPast)
        guard today else { return Array(dayHours.prefix(12)) }
        let upcoming = dayHours.filter { hour in
            guard let date = WeatherDateFormatting.hour.date(from: hour.time) else { return false }
            return date >= Date()
        }
        return Array((upcoming.isEmpty ? dayHours : upcoming).prefix(12))
    }
    private var selectedHourAxisIndices: [Int] {
        Array(stride(from: 0, to: selectedHours.count, by: 4))
    }
    private var temperatureRange: ClosedRange<Double> {
        let lows = weather.daily.map(\.low)
        let highs = weather.daily.map(\.high)
        return (lows.min() ?? 0)...(highs.max() ?? 1)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let selectedDay {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(selectedDay.date.formattedForecastDate)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 14) {
                            Image(systemName: WeatherSymbol.symbol(for: selectedDay.weatherCode))
                                .modifier(WeatherConditionSymbolStyle(weatherCode: selectedDay.weatherCode))
                                .font(.system(size: 58))
                                .frame(width: 72)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(Int(selectedDay.high.rounded()))° / \(Int(selectedDay.low.rounded()))°")
                                    .font(.system(size: 34, weight: .light, design: .rounded))
                                    .monospacedDigit()
                                Text(WeatherSymbol.description(for: selectedDay.weatherCode))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            VStack(spacing: 4) {
                                Image(systemName: WeatherSymbol.precipitationSymbol(for: selectedDay.weatherCode))
                                    .foregroundStyle(.cyan)
                                Text("\(selectedDay.precipitationProbability)%")
                                    .font(.title3.weight(.semibold))
                                Text(WeatherSymbol.precipitationName(for: selectedDay.weatherCode))
                                    .font(.caption2).foregroundStyle(.secondary)
                                if let amount = selectedDay.precipitationAmount {
                                    Text(precipitationUnit.formattedAmount(amount))
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(.secondary)
                                    Text(WeatherSymbol.precipitationAmountLabel(for: selectedDay.weatherCode))
                                        .font(.caption2).foregroundStyle(.tertiary)
                                }
                            }
                        }
                        HStack {
                            Label("High", systemImage: "thermometer.high")
                            Spacer()
                            Text("\(Int(selectedDay.high.rounded()))\(temperatureUnit.symbol)")
                                .fontWeight(.semibold)
                            Spacer().frame(width: 18)
                            Label("Low", systemImage: "thermometer.low")
                            Spacer()
                            Text("\(Int(selectedDay.low.rounded()))\(temperatureUnit.symbol)")
                                .fontWeight(.semibold)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .contentTransition(.numericText())

                    VStack(alignment: .leading, spacing: 14) {
                        Text("10-day outlook")
                            .font(.title3.weight(.semibold))
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: horizontalSizeClass == .regular ? 5 : 2), spacing: 10) {
                            ForEach(weather.daily) { day in
                                Button {
                                    withAnimation(.snappy(duration: 0.28)) { selectedDayID = day.id }
                                } label: {
                                    VStack(spacing: 8) {
                                        Text(day.dayLabel == "Today" ? "Today" : day.date.shortWeekday)
                                            .font(.caption.weight(.semibold))
                                            .lineLimit(1)
                                        Image(systemName: WeatherSymbol.symbol(for: day.weatherCode))
                                            .modifier(WeatherConditionSymbolStyle(weatherCode: day.weatherCode))
                                            .font(.title2)
                                            .frame(height: 30)
                                        Text("\(Int(day.high.rounded()))°")
                                            .font(.subheadline.weight(.semibold))
                                            .monospacedDigit()
                                        Text("\(Int(day.low.rounded()))°")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                        if day.precipitationProbability > 0 {
                                            Label("\(day.precipitationProbability)%",
                                                  systemImage: WeatherSymbol.precipitationSymbol(for: day.weatherCode))
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(.cyan)
                                        } else {
                                            Text(" ").font(.caption2)
                                        }
                                        if let amount = day.precipitationAmount {
                                            Text(precipitationUnit.formattedAmount(amount))
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(selectedDayID == day.id ? Color.cyan.opacity(0.13) : Color.clear,
                                                in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 19, style: .continuous)
                                            .strokeBorder(selectedDayID == day.id ? Color.cyan.opacity(0.42) : Color.primary.opacity(0.07), lineWidth: 1)
                                    }
                                    .glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                                    .contentShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(day.dayLabel), high \(Int(day.high)) degrees, low \(Int(day.low)) degrees")
                                .accessibilityAddTraits(selectedDayID == day.id ? .isSelected : [])
                            }
                        }
                    }
                    .padding(18)
                    .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 26, style: .continuous))

                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("Hourly forecast")
                                .font(.title3.weight(.semibold))
                            Spacer()
                            Text(selectedHours.isEmpty ? "Daily summary" : "\(selectedHours.count) hours")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if selectedHours.isEmpty {
                            ContentUnavailableView("Hourly detail unavailable", systemImage: "clock",
                                description: Text("Hourly predictions are not available for this day."))
                                .frame(minHeight: 130)
                        } else {
                            Chart {
                                ForEach(selectedHours.indices, id: \.self) { index in
                                    let hour = selectedHours[index]
                                    AreaMark(x: .value("Hour index", index), y: .value("Temperature", hour.temperature))
                                        .foregroundStyle(.orange.opacity(0.14))
                                        .interpolationMethod(.catmullRom)
                                    LineMark(x: .value("Hour index", index), y: .value("Temperature", hour.temperature))
                                        .foregroundStyle(.orange)
                                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                                        .interpolationMethod(.catmullRom)
                                    PointMark(x: .value("Hour index", index), y: .value("Temperature", hour.temperature))
                                        .foregroundStyle(.orange)
                                }
                            }
                            .chartXAxis {
                                AxisMarks(values: selectedHourAxisIndices) { axisValue in
                                    AxisValueLabel {
                                        if let index = axisValue.as(Int.self), selectedHours.indices.contains(index) {
                                            Text(selectedHours[index].hourLabel)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                            .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) }
                            .frame(height: 170)

                            Chart(selectedHours) { hour in
                                BarMark(x: .value("Hour", hour.hourLabel), y: .value("Rain chance", hour.precipitationProbability))
                                    .foregroundStyle(.cyan)
                                    .cornerRadius(4)
                            }
                            .chartYScale(domain: 0...100)
                            .chartYAxis { AxisMarks(position: .leading, values: [0, 50, 100]) }
                            .chartXAxis {
                                AxisMarks(values: selectedHours.indices.filter { $0.isMultiple(of: 4) }) { value in
                                    AxisValueLabel {
                                        if let index = value.as(Int.self), selectedHours.indices.contains(index) {
                                            Text(selectedHours[index].hourLabel).font(.caption2).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                            .chartPlotStyle { plot in plot.padding(.bottom, 8) }
                            .frame(height: 185)
                        }
                    }
                    .padding(18)
                    .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 26, style: .continuous))

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Daily forecast")
                            .font(.title3.weight(.semibold))
                        ForEach(weather.daily) { day in
                            Button {
                                withAnimation(.snappy(duration: 0.25)) { selectedDayID = day.id }
                            } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(day.dayLabel)
                                            .font(.subheadline.weight(.semibold))
                                        Text(day.date.formattedForecastDate)
                                            .font(.caption2).foregroundStyle(.secondary)
                                    }
                                    .frame(width: 84, alignment: .leading)
                                    Image(systemName: WeatherSymbol.symbol(for: day.weatherCode))
                                        .modifier(WeatherConditionSymbolStyle(weatherCode: day.weatherCode))
                                        .frame(width: 28)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Label("\(day.precipitationProbability)%",
                                              systemImage: WeatherSymbol.precipitationSymbol(for: day.weatherCode))
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(.cyan)
                                        if let amount = day.precipitationAmount {
                                            Text(precipitationUnit.formattedAmount(amount))
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .frame(width: 60, alignment: .leading)
                                    GeometryReader { proxy in
                                        let span = max(temperatureRange.upperBound - temperatureRange.lowerBound, 1)
                                        let start = (day.low - temperatureRange.lowerBound) / span
                                        let width = (day.high - day.low) / span
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(.quaternary)
                                            Capsule()
                                                .fill(LinearGradient(colors: [.cyan, .orange], startPoint: .leading, endPoint: .trailing))
                                                .frame(width: max(5, proxy.size.width * width))
                                                .offset(x: proxy.size.width * start)
                                        }
                                    }
                                    .frame(height: 6)
                                    Text("\(Int(day.high.rounded()))°")
                                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                                    Text("\(Int(day.low.rounded()))°")
                                        .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                                }
                                .padding(.vertical, 9)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if day.id != weather.daily.last?.id { Divider().opacity(0.4) }
                        }
                    }
                    .padding(18)
                    .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                }
            }
            .padding(18)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .background { AtmosPageBackground(isDark: AtmosWeatherTheme.isDark(weather)) }
        .environment(\.colorScheme, AtmosWeatherTheme.colorScheme(for: weather))
        .navigationTitle("10-day forecast")
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension String {
    var shortWeekday: String {
        guard let date = WeatherDateFormatting.day.date(from: self) else { return self }
        return date.formatted(.dateTime.weekday(.abbreviated))
    }
    var formattedForecastDate: String {
        guard let date = WeatherDateFormatting.day.date(from: self) else { return self }
        return date.formatted(date: .complete, time: .omitted)
    }
}

struct RadarDetailView: View {
    let weather: WeatherSnapshot
    @State private var catalog: RadarFrameCatalog?
    @State private var frames: [RadarFrame] = []
    @State private var selectedIndex = 0
    @State private var isPlaying = false
    @State private var loadError: String?
    @State private var frameReferenceDate = Date()

    private var selectedFrame: RadarFrame? { frames.indices.contains(selectedIndex) ? frames[selectedIndex] : nil }
    private var forecastTimeZone: TimeZone {
        guard let identifier = weather.timezone,
              let timeZone = TimeZone(identifier: identifier) else { return .current }
        return timeZone
    }
    private var selectedFrameTime: String {
        guard let date = selectedFrame?.date else { return "Loading radar frames…" }
        let formatter = DateFormatter()
        formatter.timeZone = forecastTimeZone
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            RainRadarMap(
                coordinate: CLLocationCoordinate2D(latitude: weather.latitude, longitude: weather.longitude),
                framePath: selectedFrame?.path,
                radarHost: catalog?.host ?? "https://tilecache.rainviewer.com"
            )
            .ignoresSafeArea(edges: .bottom)

            VStack(spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(isPlaying ? "Radar playback" : "Precipitation radar")
                            .font(.headline)
                        Text(selectedFrameTime)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !frames.isEmpty {
                        Button {
                            withAnimation(.snappy) { isPlaying.toggle() }
                        } label: {
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                .font(.headline)
                                .frame(width: 42, height: 42)
                                .glassEffect(.clear.interactive(), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isPlaying ? "Pause radar animation" : "Play radar animation")
                    }
                }

                if frames.count > 1 {
                    Slider(
                        value: Binding(
                            get: { Double(selectedIndex) },
                            set: { value in
                                selectedIndex = min(max(Int(value.rounded()), 0), frames.count - 1)
                                isPlaying = false
                            }
                        ),
                        in: 0...Double(frames.count - 1),
                        step: 1
                    )
                    HStack {
                        Text(frames.first.map { timeOffsetLabel(for: $0) } ?? "")
                        Spacer()
                        Text(frames.last.map { timeOffsetLabel(for: $0) } ?? "")
                    }
                    .font(.caption2.monospacedDigit())
                }

                if let loadError {
                    Text(loadError).font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Label("RainViewer", systemImage: "dot.radiowaves.left.and.right")
                    Spacer()
                    Text("15-min steps · full available range").foregroundStyle(.secondary)
                }
                .font(.caption2)
            }
            .padding(16)
            .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding()
        }
        .background { AtmosPageBackground(isDark: AtmosWeatherTheme.isDark(weather)) }
        .environment(\.colorScheme, AtmosWeatherTheme.colorScheme(for: weather))
        .navigationTitle("Radar")
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadFrames() }
        .task(id: isPlaying) {
            guard isPlaying else { return }
            while !Task.isCancelled && isPlaying && !frames.isEmpty {
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled, isPlaying else { break }
                withAnimation(.linear(duration: 0.25)) {
                    selectedIndex = (selectedIndex + 1) % frames.count
                }
            }
        }
    }

    @MainActor
    private func loadFrames() async {
        do {
            let result = try await RadarFrameCatalog.fetch()
            frameReferenceDate = .now
            let sampledFrames = result.sampledFrames(every: 15 * 60)
            guard !sampledFrames.isEmpty else {
                loadError = "No radar frames are currently available."
                return
            }
            catalog = result
            frames = sampledFrames
            selectedIndex = frames.lastIndex(where: { $0.date <= frameReferenceDate }) ?? max(0, frames.count - 1)
            loadError = nil
        } catch {
            loadError = "Radar frames are temporarily unavailable. Pull to try again."
        }
    }

    private func timeOffsetLabel(for frame: RadarFrame) -> String {
        let offset = frame.date.timeIntervalSince(frameReferenceDate)
        let minutes = Int(abs(offset) / 60)
        guard minutes >= 5 else { return "Now" }
        if minutes >= 60 {
            let hours = minutes / 60
            return offset < 0 ? "\(hours)h ago" : "+\(hours)h"
        }
        return offset < 0 ? "\(minutes)m ago" : "+\(minutes)m"
    }
}
