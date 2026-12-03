// Models.swift
// Data models for the native WhisperMap replica.
// All networking is against public, free services (Nominatim / OSRM /
// Overpass). No subscription, no paywall, no vendor server involved.

import Foundation
import CoreLocation

// MARK: - Place (search result)

struct Place: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let address: String
    let coordinate: CLLocationCoordinate2D

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: Place, rhs: Place) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Lane guidance (from OSRM intersections)

struct Lane: Hashable {
    /// Arrow keys for this lane, e.g. ["left"], ["straight"], ["right"].
    let indications: [String]
    /// Whether this lane may be used for the upcoming maneuver.
    let valid: Bool
}

// MARK: - Route step (one OSRM maneuver)

struct RouteStep: Identifiable {
    let id = UUID()
    /// Chinese instruction, e.g. "前方 200 米左转，进入南京东路".
    let instruction: String
    /// Distance of this step in meters.
    let distance: Double
    /// Duration of this step in seconds.
    let duration: Double
    /// Where the maneuver happens.
    let maneuverLocation: CLLocationCoordinate2D
    /// Road name of this step, may be empty.
    let roadName: String
    /// OSRM maneuver type, e.g. "turn", "depart", "arrive".
    let maneuverType: String
    /// OSRM maneuver modifier, e.g. "left", "slight right".
    let maneuverModifier: String
    /// Lane guidance for the maneuver, empty when the route data has none.
    let lanes: [Lane]
    /// SF Symbol name for the maneuver arrow.
    let symbolName: String
}

// MARK: - Route plan (one OSRM route)

struct RoutePlan {
    let destination: Place
    let distance: Double
    let duration: Double
    /// Full route polyline coordinates (longitude/latitude from GeoJSON).
    let coordinates: [CLLocationCoordinate2D]
    let steps: [RouteStep]
    /// Traffic-light nodes found near the route (best effort).
    var trafficLights: [CLLocationCoordinate2D] = []
    /// Whether the traffic-light lookup was attempted and finished.
    var trafficLightsLoaded = false
}

// MARK: - Favorite place (UserDefaults)

struct Favorite: Identifiable, Codable {
    let id: UUID
    let name: String
    let address: String
    let latitude: Double
    let longitude: Double

    init(id: UUID = UUID(), name: String, address: String, coordinate: CLLocationCoordinate2D) {
        self.id = id
        self.name = name
        self.address = address
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var asPlace: Place {
        Place(name: name, address: address, coordinate: coordinate)
    }
}

// MARK: - Trip record (UserDefaults)

struct Trip: Identifiable, Codable {
    let id: UUID
    let date: Date
    let originName: String
    let destinationName: String
    let distance: Double
    let duration: Double

    init(id: UUID = UUID(), date: Date = Date(), originName: String, destinationName: String, distance: Double, duration: Double) {
        self.id = id
        self.date = date
        self.originName = originName
        self.destinationName = destinationName
        self.distance = distance
        self.duration = duration
    }
}

// MARK: - Chat message

struct ChatMessage: Identifiable {
    enum Role {
        case user
        case assistant
    }

    let id = UUID()
    let role: Role
    let text: String
    let date: Date
}

// MARK: - AI settings (UserDefaults)

struct AISettings: Codable {
    /// OpenAI-compatible API key. Empty means offline mode.
    var apiKey: String = ""
    /// Base URL, e.g. https://api.openai.com/v1
    var baseURL: String = "https://api.openai.com/v1"
    /// Model name, e.g. gpt-4o-mini
    var model: String = "gpt-4o-mini"

    var hasKey: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// MARK: - Navigation state

enum NavigationState: Equatable {
    case idle
    case planning
    case routeReady
    case navigating
    case arrived
    case offRoute
}

// MARK: - Formatting helpers

enum Format {
    static func distance(_ meters: Double) -> String {
        if meters < 1000 {
            return "\(Int(meters)) 米"
        }
        let km = meters / 1000
        if km < 10 {
            return String(format: "%.1f 公里", km)
        }
        return "\(Int(km)) 公里"
    }

    static func duration(_ seconds: Double) -> String {
        let total = Int(seconds)
        if total < 60 {
            return "\(total) 秒"
        }
        let minutes = total / 60
        if minutes < 60 {
            return "\(minutes) 分钟"
        }
        return "\(minutes / 60) 小时 \(minutes % 60) 分钟"
    }

    static func date(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "MM月d日 HH:mm"
        return formatter.string(from: date)
    }
}
