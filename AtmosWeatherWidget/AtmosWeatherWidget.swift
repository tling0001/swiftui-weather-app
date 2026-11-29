import SwiftUI
import WidgetKit

struct AtmosWeatherEntry: TimelineEntry {
    let date: Date
    let weather: WidgetWeatherSnapshot?
}
struct AtmosWeatherProvider: TimelineProvider {
    func placeholder(in context: Context) -> AtmosWeatherEntry { AtmosWeatherEntry(date: .now, weather: nil) }
    func getSnapshot(in context: Context, completion: @escaping (AtmosWeatherEntry) -> Void) {
        completion(AtmosWeatherEntry(date: .now, weather: WidgetWeatherCache.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<AtmosWeatherEntry>) -> Void) {
        completion(Timeline(entries: [AtmosWeatherEntry(date: .now, weather: WidgetWeatherCache.load())], policy: .after(.now.addingTimeInterval(1800))))
    }
}
struct AtmosWeatherWidgetView: View {
    let entry: AtmosWeatherEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("ATMOS", systemImage: "cloud.sun.fill").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                Spacer()
                Text("NOW").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
            if let weather = entry.weather {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(weather.place).font(.headline).lineLimit(1)
                        Text(weather.condition).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: weather.symbol).symbolRenderingMode(.multicolor).font(.system(size: 30))
                    Text("\(weather.temperature)°").font(.system(size: 38, weight: .light, design: .rounded)).minimumScaleFactor(0.7).lineLimit(1)
                }
                Spacer(minLength: 0)
                Text("H: \(weather.high)°   L: \(weather.low)°").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            } else {
                Spacer()
                Text("Open Atmos to load your forecast.").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding()
        .containerBackground(.background, for: .widget)
    }
}
@main
struct AtmosWeatherWidget: Widget {
    let kind = "AtmosWeatherWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AtmosWeatherProvider()) { entry in
            AtmosWeatherWidgetView(entry: entry)
        }
        .configurationDisplayName("Atmos Weather")
        .description("Current conditions and today's high and low.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
