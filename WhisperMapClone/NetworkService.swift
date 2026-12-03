// NetworkService.swift
// Public, free services only: Nominatim for place search, OSRM for
// routing, Overpass for traffic lights. No API key, no vendor server.

import Foundation
import CoreLocation

enum NetworkError: Error, LocalizedError {
    case badResponse
    case noRoute
    case decoding

    var errorDescription: String? {
        switch self {
        case .badResponse:
            return "网络请求失败，请检查网络后重试"
        case .noRoute:
            return "没有找到路线，请换个目的地试试"
        case .decoding:
            return "路线数据解析失败"
        }
    }
}

final class NetworkService {
    static let shared = NetworkService()

    private let session: URLSession
    private let nominatimBase = "https://nominatim.openstreetmap.org/search"
    private let osrmBase = "https://router.project-osrm.org/route/v1/driving"
    private let overpassBase = "https://overpass-api.de/api/interpreter"

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 30
        self.session = URLSession(configuration: config)
    }

    // MARK: - Place search (Nominatim)

    struct NominatimItem: Decodable {
        let display_name: String
        let lat: String
        let lon: String
    }

    func searchPlaces(query: String, completion: @escaping (Result<[Place], Error>) -> Void) {
        var components = URLComponents(string: nominatimBase)
        components?.queryItems = [
            URLQueryItem(name: "format", value: "jsonv2"),
            URLQueryItem(name: "addressdetails", value: "1"),
            URLQueryItem(name: "limit", value: "8"),
            URLQueryItem(name: "accept-language", value: "zh-CN"),
            URLQueryItem(name: "q", value: query),
        ]
        guard let url = components?.url else {
            completion(.failure(NetworkError.badResponse))
            return
        }
        var request = URLRequest(url: url)
        request.setValue("WhisperMap-Clone/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        session.dataTask(with: request) { data, response, error in
            if error != nil {
                completion(.failure(NetworkError.badResponse))
                return
            }
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let data = data else {
                completion(.failure(NetworkError.badResponse))
                return
            }
            do {
                let items = try JSONDecoder().decode([NominatimItem].self, from: data)
                let places: [Place] = items.compactMap { item in
                    guard let lat = Double(item.lat), let lon = Double(item.lon) else {
                        return nil
                    }
                    let parts = item.display_name.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                    let name = parts.first ?? item.display_name
                    let address = parts.dropFirst().joined(separator: "，")
                    return Place(name: name, address: address, coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon))
                }
                completion(.success(places))
            } catch {
                completion(.failure(NetworkError.decoding))
            }
        }.resume()
    }

    // MARK: - Routing (OSRM)

    struct OSRMResponse: Decodable {
        struct Route: Decodable {
            let distance: Double
            let duration: Double
            let geometry: Geometry
            let legs: [Leg]
        }
        struct Geometry: Decodable {
            let coordinates: [[Double]]
        }
        struct Leg: Decodable {
            let steps: [Step]
        }
        struct Step: Decodable {
            let distance: Double
            let duration: Double
            let name: String
            let maneuver: Maneuver
            let intersections: [Intersection]?
        }
        struct Maneuver: Decodable {
            let type: String
            let modifier: String?
            let location: [Double]
        }
        struct Intersection: Decodable {
            let location: [Double]?
            let lanes: [OSRMLane]?
        }
        struct OSRMLane: Decodable {
            let valid: Bool
            let indications: [String]
        }
        let routes: [Route]
    }

    func planRoute(from origin: CLLocationCoordinate2D, to destination: Place, completion: @escaping (Result<RoutePlan, Error>) -> Void) {
        let coord = "\(origin.longitude),\(origin.latitude);\(destination.coordinate.longitude),\(destination.coordinate.latitude)"
        var components = URLComponents(string: "\(osrmBase)/\(coord)")
        components?.queryItems = [
            URLQueryItem(name: "overview", value: "full"),
            URLQueryItem(name: "geometries", value: "geojson"),
            URLQueryItem(name: "steps", value: "true"),
            URLQueryItem(name: "language", value: "zh-CN"),
        ]
        guard let url = components?.url else {
            completion(.failure(NetworkError.badResponse))
            return
        }
        var request = URLRequest(url: url)
        request.setValue("WhisperMap-Clone/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        session.dataTask(with: request) { data, response, error in
            if error != nil {
                completion(.failure(NetworkError.badResponse))
                return
            }
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let data = data else {
                completion(.failure(NetworkError.badResponse))
                return
            }
            do {
                let decoded = try JSONDecoder().decode(OSRMResponse.self, from: data)
                guard let route = decoded.routes.first, !route.legs.isEmpty else {
                    completion(.failure(NetworkError.noRoute))
                    return
                }
                let coordinates: [CLLocationCoordinate2D] = route.geometry.coordinates.compactMap { pair in
                    guard pair.count >= 2 else { return nil }
                    return CLLocationCoordinate2D(latitude: pair[1], longitude: pair[0])
                }
                var steps: [RouteStep] = []
                for leg in route.legs {
                    for raw in leg.steps {
                        guard raw.maneuver.location.count >= 2 else { continue }
                        let location = CLLocationCoordinate2D(latitude: raw.maneuver.location[1], longitude: raw.maneuver.location[0])
                        let modifier = raw.maneuver.modifier ?? ""
                        let instruction = Self.chineseInstruction(
                            type: raw.maneuver.type,
                            modifier: modifier,
                            road: raw.name,
                            distance: raw.distance
                        )
                        var lanes: [Lane] = []
                        if let intersections = raw.intersections {
                            for inter in intersections {
                                if let osrmLanes = inter.lanes, !osrmLanes.isEmpty {
                                    lanes = osrmLanes.map { Lane(indications: $0.indications, valid: $0.valid) }
                                    break
                                }
                            }
                        }
                        steps.append(RouteStep(
                            instruction: instruction,
                            distance: raw.distance,
                            duration: raw.duration,
                            maneuverLocation: location,
                            roadName: raw.name,
                            maneuverType: raw.maneuver.type,
                            maneuverModifier: modifier,
                            lanes: lanes,
                            symbolName: Self.symbolName(type: raw.maneuver.type, modifier: modifier)
                        ))
                    }
                }
                guard !steps.isEmpty else {
                    completion(.failure(NetworkError.noRoute))
                    return
                }
                let plan = RoutePlan(
                    destination: destination,
                    distance: route.distance,
                    duration: route.duration,
                    coordinates: coordinates,
                    steps: steps
                )
                completion(.success(plan))
            } catch {
                completion(.failure(NetworkError.decoding))
            }
        }.resume()
    }

    // MARK: - Traffic lights (Overpass, best effort)

    struct OverpassResponse: Decodable {
        struct Element: Decodable {
            let lat: Double?
            let lon: Double?
        }
        let elements: [Element]
    }

    /// Counts highway=traffic_signals nodes inside the route bounding box.
    /// Returns an empty array on any failure; the caller hides the UI then.
    func fetchTrafficLights(bbox: (south: Double, west: Double, north: Double, east: Double), completion: @escaping ([CLLocationCoordinate2D]) -> Void) {
        let query = "[out:json][timeout:15];node[\"highway\"=\"traffic_signals\"](\(bbox.south),\(bbox.west),\(bbox.north),\(bbox.east));out body;"
        var components = URLComponents(string: overpassBase)
        components?.queryItems = [URLQueryItem(name: "data", value: query)]
        guard let url = components?.url else {
            completion([])
            return
        }
        var request = URLRequest(url: url)
        request.setValue("WhisperMap-Clone/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 18
        session.dataTask(with: request) { data, response, error in
            if error != nil {
                completion([])
                return
            }
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let data = data else {
                completion([])
                return
            }
            do {
                let decoded = try JSONDecoder().decode(OverpassResponse.self, from: data)
                let coords: [CLLocationCoordinate2D] = decoded.elements.compactMap { element in
                    guard let lat = element.lat, let lon = element.lon else { return nil }
                    return CLLocationCoordinate2D(latitude: lat, longitude: lon)
                }
                completion(coords)
            } catch {
                completion([])
            }
        }.resume()
    }

    // MARK: - Chinese maneuver text

    /// Mirrors the instruction wording used by the previous web replica.
    static func chineseInstruction(type: String, modifier: String, road: String, distance: Double) -> String {
        let onto = road.isEmpty ? "" : "，进入\(road)"
        let along = road.isEmpty ? "" : "，沿\(road)继续"
        let distText: String
        if distance >= 1000 {
            distText = String(format: "前方 %.1f 公里", distance / 1000)
        } else if distance > 0 {
            distText = "前方 \(Int(distance)) 米"
        } else {
            distText = ""
        }
        let core: String
        switch type {
        case "depart":
            core = road.isEmpty ? "出发" : "出发，沿\(road)行驶"
        case "arrive":
            core = "到达目的地"
        case "roundabout", "rotary":
            core = "进入环岛" + onto
        case "roundabout turn", "exit roundabout", "exit rotary":
            core = "驶出环岛" + onto
        case "merge":
            core = "汇入" + (road.isEmpty ? "主路" : road)
        case "on ramp":
            core = "驶入匝道" + onto
        case "off ramp":
            core = "驶出匝道" + onto
        case "fork":
            if modifier == "left" {
                core = "在岔路口靠左" + onto
            } else if modifier == "right" {
                core = "在岔路口靠右" + onto
            } else {
                core = "经过岔路口" + onto
            }
        case "end of road":
            if modifier == "left" {
                core = "到道路尽头左转" + onto
            } else if modifier == "right" {
                core = "到道路尽头右转" + onto
            } else {
                core = "到道路尽头" + onto
            }
        case "continue", "new name":
            core = road.isEmpty ? "继续直行" : "继续沿\(road)行驶"
        case "notification":
            core = road.isEmpty ? "继续行驶" : "沿\(road)行驶"
        case "turn":
            switch modifier {
            case "left":
                core = "左转" + onto
            case "right":
                core = "右转" + onto
            case "slight left":
                core = "稍向左转" + onto
            case "slight right":
                core = "稍向右转" + onto
            case "sharp left":
                core = "急左转" + onto
            case "sharp right":
                core = "急右转" + onto
            case "uturn":
                core = "掉头" + onto
            case "straight":
                core = "直行" + along
            default:
                core = road.isEmpty ? "继续行驶" : "沿\(road)行驶"
            }
        default:
            core = road.isEmpty ? "继续行驶" : "沿\(road)行驶"
        }
        if distText.isEmpty {
            return core
        }
        return "\(distText)，\(core)"
    }

    /// SF Symbol for a maneuver, used on the phone and in CarPlay.
    static func symbolName(type: String, modifier: String) -> String {
        switch type {
        case "depart":
            return "arrow.up"
        case "arrive":
            return "mappin"
        case "roundabout", "rotary", "roundabout turn", "exit roundabout", "exit rotary":
            return "arrow.clockwise.circle"
        case "merge":
            return "arrow.merge"
        case "on ramp":
            return "arrow.up.right"
        case "off ramp":
            return "arrow.up.right"
        case "fork":
            return "arrow.triangle.branch"
        case "end of road":
            return modifier == "left" ? "arrow.turn.up.left" : "arrow.turn.up.right"
        case "turn":
            switch modifier {
            case "left":
                return "arrow.turn.up.left"
            case "right":
                return "arrow.turn.up.right"
            case "slight left":
                return "arrow.up.left"
            case "slight right":
                return "arrow.up.right"
            case "sharp left":
                return "arrow.turn.up.left"
            case "sharp right":
                return "arrow.turn.up.right"
            case "uturn":
                return "arrow.uturn.left"
            case "straight":
                return "arrow.up"
            default:
                return "arrow.up"
            }
        default:
            return "arrow.up"
        }
    }

    /// SF Symbol for a lane indication arrow.
    static func laneSymbol(_ indication: String) -> String {
        switch indication {
        case "uturn":
            return "arrow.uturn.left"
        case "sharp left":
            return "arrow.turn.up.left"
        case "left":
            return "arrow.turn.up.left"
        case "slight left":
            return "arrow.up.left"
        case "straight":
            return "arrow.up"
        case "slight right":
            return "arrow.up.right"
        case "right":
            return "arrow.turn.up.right"
        case "sharp right":
            return "arrow.turn.up.right"
        default:
            return "arrow.up"
        }
    }
}
