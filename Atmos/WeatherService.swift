import Foundation

enum WeatherServiceError: LocalizedError {
    case invalidResponse
    case httpStatus(Int)
    case noResults

    var errorDescription: String? {
        switch self {
        case .invalidResponse: "The weather service returned an unexpected response."
        case .httpStatus(let status): "The weather service returned HTTP \(status). Please try again."
        case .noResults: "No matching places were found."
        }
    }
}

struct WeatherService {
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 60
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    func searchPlaces(_ query: String) async throws -> [GeocodingResult] {
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        components.queryItems = [
            URLQueryItem(name: "name", value: query),
            URLQueryItem(name: "count", value: "8"),
            URLQueryItem(name: "language", value: Locale.current.language.languageCode?.identifier ?? "en"),
            URLQueryItem(name: "format", value: "json")
        ]
        let (data, response) = try await session.data(from: components.url!)
        guard let http = response as? HTTPURLResponse else {
            throw WeatherServiceError.invalidResponse
        }
        guard http.statusCode == 200 else {
            throw WeatherServiceError.httpStatus(http.statusCode)
        }
        return try JSONDecoder().decode(GeocodingResponse.self, from: data).results ?? []
    }

    func forecast(latitude: Double, longitude: Double, placeName: String, country: String = "", temperatureUnit: TemperatureUnit = .fahrenheit, windUnit: WindUnit = .mph, precipitationUnit: PrecipitationUnit = .inch) async throws -> WeatherSnapshot {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation,weather_code,wind_speed_10m"),
            URLQueryItem(name: "hourly", value: "temperature_2m,precipitation_probability,weather_code"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset,uv_index_max"),
            URLQueryItem(name: "temperature_unit", value: temperatureUnit.apiValue),
            URLQueryItem(name: "wind_speed_unit", value: windUnit.apiValue),
            URLQueryItem(name: "precipitation_unit", value: precipitationUnit.apiValue),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "10")
        ]
        let (data, response) = try await session.data(from: components.url!)
        guard let http = response as? HTTPURLResponse else { throw WeatherServiceError.invalidResponse }
        guard http.statusCode == 200 else { throw WeatherServiceError.httpStatus(http.statusCode) }
        let decoded = try JSONDecoder().decode(ForecastResponse.self, from: data)
        let current = decoded.current
        let daily = decoded.daily
        let hourly = decoded.hourly
        let dayForecasts = daily.time.indices.map { index in
            DailyForecast(
                date: daily.time[index],
                high: daily.temperature_2m_max[index],
                low: daily.temperature_2m_min[index],
                weatherCode: daily.weather_code[index],
                precipitationProbability: daily.precipitation_probability_max.indices.contains(index) ? (daily.precipitation_probability_max[index] ?? 0) : 0
            )
        }
        let hourForecasts = hourly.time.indices.prefix(24).map { index in
            HourlyForecast(
                time: hourly.time[index],
                temperature: hourly.temperature_2m[index],
                precipitationProbability: hourly.precipitation_probability.indices.contains(index) ? (hourly.precipitation_probability[index] ?? 0) : 0,
                weatherCode: hourly.weather_code[index]
            )
        }
        return WeatherSnapshot(
            name: placeName,
            country: country,
            latitude: latitude,
            longitude: longitude,
            current: CurrentWeather(
                temperature: current.temperature_2m,
                feelsLike: current.apparent_temperature,
                humidity: current.relative_humidity_2m,
                precipitation: current.precipitation,
                windSpeed: current.wind_speed_10m,
                weatherCode: current.weather_code,
                isDay: current.is_day == 1,
                high: daily.temperature_2m_max.first ?? current.temperature_2m,
                low: daily.temperature_2m_min.first ?? current.temperature_2m,
                sunrise: daily.sunrise.first.flatMap { $0 } ?? "",
                sunset: daily.sunset.first.flatMap { $0 } ?? "",
                uvIndex: daily.uv_index_max.first.flatMap { $0 } ?? 0
            ),
            hourly: Array(hourForecasts),
            daily: dayForecasts
        )
    }
}
