import SwiftUI
import Charts
import MapKit

struct HourlyForecastView: View {
    let weather: WeatherSnapshot
    let temperatureUnit: TemperatureUnit
    @State private var selectedHour: HourlyForecast.ID?
    private var selected: HourlyForecast? { weather.hourly.first { $0.id == selectedHour } ?? weather.hourly.first }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let selected {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(selected.hourLabel).font(.title2.weight(.semibold))
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text("\(Int(selected.temperature.rounded()))\(temperatureUnit.symbol)")
                                .font(.system(size: 58, weight: .light, design: .rounded)).monospacedDigit()
                            Label(WeatherSymbol.description(for: selected.weatherCode), systemImage: WeatherSymbol.symbol(for: selected.weatherCode))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Label("\(selected.precipitationProbability)% chance of precipitation", systemImage: "drop.fill")
                            .font(.subheadline).foregroundStyle(.cyan)
                    }
                    .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 14) {
                    Text("Next 24 hours").font(.headline)
                    Chart(Array(weather.hourly.prefix(24))) { hour in
                        LineMark(x: .value("Time", hour.hourLabel), y: .value("Temperature", hour.temperature))
                            .interpolationMethod(.catmullRom).lineStyle(StrokeStyle(lineWidth: 3))
                        AreaMark(x: .value("Time", hour.hourLabel), y: .value("Temperature", hour.temperature))
                            .foregroundStyle(.cyan.opacity(0.12))
                        PointMark(x: .value("Time", hour.hourLabel), y: .value("Temperature", hour.temperature))
                            .foregroundStyle(selectedHour == hour.id ? .orange : .cyan)
                    }
                    .chartXAxis(.hidden).frame(height: 180)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(weather.hourly.prefix(48)) { hour in
                                Button { withAnimation(.snappy) { selectedHour = hour.id } } label: {
                                    VStack(spacing: 9) {
                                        Text(hour.hourLabel).font(.caption.weight(.medium))
                                        Image(systemName: WeatherSymbol.symbol(for: hour.weatherCode)).symbolRenderingMode(.multicolor)
                                        Text("\(Int(hour.temperature.rounded()))°").font(.subheadline.weight(.semibold)).monospacedDigit()
                                        Label("\(hour.precipitationProbability)%", systemImage: "drop.fill")
                                            .font(.caption2).foregroundStyle(.cyan)
                                    }
                                    .frame(width: 64).padding(.vertical, 12)
                                    .background(selectedHour == hour.id ? Color.cyan.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 18))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }.padding(18).glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26))
            }.padding(18)
        }
        .navigationTitle("Hourly forecast").navigationBarTitleDisplayMode(.inline)
    }
}

struct TenDayForecastView: View {
    let weather: WeatherSnapshot
    let temperatureUnit: TemperatureUnit
    @State private var selectedDayID: DailyForecast.ID?
    private var selectedDay: DailyForecast? { weather.daily.first { $0.id == selectedDayID } ?? weather.daily.first }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if let selectedDay {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(selectedDay.dayLabel).font(.title2.weight(.semibold))
                        HStack(spacing: 18) {
                            Image(systemName: WeatherSymbol.symbol(for: selectedDay.weatherCode)).symbolRenderingMode(.multicolor).font(.system(size: 48))
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(Int(selectedDay.high.rounded()))° / \(Int(selectedDay.low.rounded()))°")
                                    .font(.system(size: 32, weight: .light, design: .rounded)).monospacedDigit()
                                Text(WeatherSymbol.description(for: selectedDay.weatherCode)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Label("\(selectedDay.precipitationProbability)%", systemImage: "drop.fill").foregroundStyle(.cyan)
                        }
                    }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26))
                    Text("10-day outlook").font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                    ForEach(weather.daily) { day in
                        Button { withAnimation(.snappy) { selectedDayID = day.id } } label: {
                            HStack(spacing: 14) {
                                Text(day.dayLabel == "Today" ? "Today" : String(day.dayLabel.prefix(3))).frame(width: 58, alignment: .leading)
                                Image(systemName: WeatherSymbol.symbol(for: day.weatherCode)).symbolRenderingMode(.multicolor).frame(width: 28)
                                Label("\(day.precipitationProbability)%", systemImage: "drop.fill").font(.caption).foregroundStyle(.cyan).frame(width: 55)
                                Spacer()
                                Text("\(Int(day.high.rounded()))°").fontWeight(.semibold).monospacedDigit()
                                Text("\(Int(day.low.rounded()))°").foregroundStyle(.secondary).monospacedDigit()
                            }
                            .padding(14).background(selectedDayID == day.id ? Color.cyan.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 18))
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(18)
        }
        .navigationTitle("10-day forecast").navigationBarTitleDisplayMode(.inline)
    }
}

struct RadarDetailView: View {
    let weather: WeatherSnapshot
    @State private var catalog: RadarFrameCatalog?
    @State private var selectedIndex = 0
    @State private var isPlaying = false
    @State private var loadError: String?

    private var frames: [RadarFrame] { catalog?.frames ?? [] }
    private var selectedFrame: RadarFrame? { frames.indices.contains(selectedIndex) ? frames[selectedIndex] : nil }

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
                        Text(selectedFrame?.date.formatted(date: .omitted, time: .shortened) ?? "Loading radar frames…")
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
                                .glassEffect(.regular.interactive(), in: Circle())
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
                        Text(frames.first?.date.formatted(date: .omitted, time: .shortened) ?? "")
                        Spacer()
                        Text("NOW")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    .font(.caption2.monospacedDigit())
                }

                if let loadError {
                    Text(loadError).font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Label("RainViewer", systemImage: "dot.radiowaves.left.and.right")
                    Spacer()
                    Text("Past and forecast frames").foregroundStyle(.secondary)
                }
                .font(.caption2)
            }
            .padding(16)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding()
        }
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
            catalog = result
            let now = Int(Date().timeIntervalSince1970)
            selectedIndex = result.frames.lastIndex(where: { $0.time <= now }) ?? max(0, result.frames.count - 1)
            loadError = nil
        } catch {
            loadError = "Radar frames are temporarily unavailable. Pull to try again."
        }
    }
}
