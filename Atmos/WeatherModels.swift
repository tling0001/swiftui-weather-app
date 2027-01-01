import Foundation

struct WeatherSnapshot: Codable, Sendable {
    let name: String
    let country: String
    let latitude: Double
    let longitude: Double
    let timezone: String?
    let current: CurrentWeather
    let hourly: [HourlyForecast]
    let daily: [DailyForecast]

    var locationTitle: String {
        country.isEmpty ? name : "\(name), \(country)"
    }
}

struct CurrentWeather: Codable, Sendable {
    let temperature: Double
    let feelsLike: Double
    let humidity: Int
    let precipitation: Double
    let windSpeed: Double
    let weatherCode: Int
    let isDay: Bool
    let high: Double
    let low: Double
    let sunrise: String
    let sunset: String
    let uvIndex: Double
}

struct HourlyForecast: Identifiable, Codable, Sendable {
    let time: String
    let temperature: Double
    let precipitationProbability: Int
    let weatherCode: Int
    var id: String { time }

    var hourLabel: String {
        guard let date = WeatherDateFormatting.hour.date(from: time) else { return "—" }
        return date.formatted(date: .omitted, time: .shortened)
    }
}

struct DailyForecast: Identifiable, Codable, Sendable {
    let date: String
    let high: Double
    let low: Double
    let weatherCode: Int
    let precipitationProbability: Int
    let precipitationAmount: Double?
    var id: String { date }

    var dayLabel: String {
        guard let parsed = WeatherDateFormatting.day.date(from: date) else { return "—" }
        if Calendar.current.isDateInToday(parsed) { return "Today" }
        return parsed.formatted(.dateTime.weekday(.wide))
    }
}

struct GeocodingResult: Decodable, Identifiable, Sendable {
    let id: Int
    let name: String
    let latitude: Double
    let longitude: Double
    let country: String?
    let admin1: String?

    var subtitle: String {
        [admin1, country].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

struct GeocodingResponse: Decodable {
    let results: [GeocodingResult]?
}

struct ForecastResponse: Decodable {
    struct Current: Decodable {
        let temperature_2m: Double
        let apparent_temperature: Double
        let relative_humidity_2m: Int
        let precipitation: Double
        let weather_code: Int
        let is_day: Int
        let wind_speed_10m: Double
    }
    struct Hourly: Decodable {
        enum CodingKeys: String, CodingKey {
            case time, temperature_2m, precipitation_probability, weather_code
        }
        let time: [String]
        let temperature_2m: [Double]
        let precipitation_probability: [Int?]
        let weather_code: [Int]

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            time = try values.decode([String].self, forKey: .time)
            temperature_2m = try values.decode([Double].self, forKey: .temperature_2m)
            precipitation_probability = try values.decodeIfPresent([Int?].self, forKey: .precipitation_probability) ?? []
            weather_code = try values.decode([Int].self, forKey: .weather_code)
        }
    }
    struct Daily: Decodable {
        enum CodingKeys: String, CodingKey {
            case time, temperature_2m_max, temperature_2m_min, weather_code
            case precipitation_probability_max, precipitation_sum, snowfall_sum, sunrise, sunset, uv_index_max
        }
        let time: [String]
        let temperature_2m_max: [Double]
        let temperature_2m_min: [Double]
        let weather_code: [Int]
        let precipitation_probability_max: [Int?]
        let precipitation_sum: [Double?]
        let snowfall_sum: [Double?]
        let sunrise: [String?]
        let sunset: [String?]
        let uv_index_max: [Double?]

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            time = try values.decode([String].self, forKey: .time)
            temperature_2m_max = try values.decode([Double].self, forKey: .temperature_2m_max)
            temperature_2m_min = try values.decode([Double].self, forKey: .temperature_2m_min)
            weather_code = try values.decode([Int].self, forKey: .weather_code)
            precipitation_probability_max = try values.decodeIfPresent([Int?].self, forKey: .precipitation_probability_max) ?? []
            precipitation_sum = try values.decodeIfPresent([Double?].self, forKey: .precipitation_sum) ?? []
            snowfall_sum = try values.decodeIfPresent([Double?].self, forKey: .snowfall_sum) ?? []
            sunrise = try values.decodeIfPresent([String?].self, forKey: .sunrise) ?? []
            sunset = try values.decodeIfPresent([String?].self, forKey: .sunset) ?? []
            uv_index_max = try values.decodeIfPresent([Double?].self, forKey: .uv_index_max) ?? []
        }
    }
    let timezone: String?
    let current: Current
    let hourly: Hourly
    let daily: Daily
}

extension ISO8601DateFormatter {
    static let local: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()
}

enum WeatherSymbol {
    static func symbol(for code: Int, isDay: Bool = true) -> String {
        switch code {
        case 0: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51, 53, 55, 56, 57: return "cloud.drizzle.fill"
        case 61, 63, 65, 66, 67: return "cloud.rain.fill"
        case 68, 69: return "cloud.sleet.fill"
        case 71, 73, 75, 77: return "cloud.snow.fill"
        case 80, 81, 82: return "cloud.heavyrain.fill"
        case 85, 86: return "cloud.snow.fill"
        case 95, 96, 99: return "cloud.bolt.rain.fill"
        default: return "cloud.sun.fill"
        }
    }

    static func precipitationSymbol(for code: Int) -> String {
        isSnowing(code) ? "snowflake" : "drop.fill"
    }

    static func precipitationName(for code: Int) -> String {
        switch code {
        case 68, 69: return "Rain and snow"
        default: return isSnowing(code) ? "Snow" : "Rain"
        }
    }

    static func isSnowing(_ code: Int) -> Bool {
        (68...69).contains(code) || (71...77).contains(code) || (85...86).contains(code)
    }

    static func precipitationAmountLabel(for code: Int) -> String {
        isSnowing(code) ? "daily snowfall" : "daily total"
    }

    static func description(for code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mostly clear"
        case 2: return "Partly cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Fog"
        case 51, 53, 55, 56, 57: return "Drizzle"
        case 61, 63, 65, 66, 67: return "Rain"
        case 68, 69: return "Rain and snow"
        case 71, 73, 75, 77, 85, 86: return "Snow"
        case 80, 81, 82: return "Rain showers"
        case 95, 96, 99: return "Thunderstorms"
        default: return "Conditions"
        }
    }
}

enum WeatherDateFormatting {
    static let hour: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return formatter
    }()

    static let day: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
