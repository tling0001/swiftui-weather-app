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
    var body: some View {
        ZStack(alignment: .bottom) {
            RainRadarMap(coordinate: CLLocationCoordinate2D(latitude: weather.latitude, longitude: weather.longitude))
                .ignoresSafeArea(edges: .bottom)
            HStack(spacing: 12) {
                Image(systemName: "dot.radiowaves.left.and.right").font(.title2)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Latest precipitation radar").font(.headline)
                    Text("RainViewer · Pan and zoom to explore").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "location.north.fill").foregroundStyle(.secondary)
            }
            .padding(16).glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22)).padding()
        }
        .navigationTitle("Radar").navigationBarTitleDisplayMode(.inline)
    }
}
