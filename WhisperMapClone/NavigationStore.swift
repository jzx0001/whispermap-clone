// NavigationStore.swift
// Central state for the native app: location, search, route, navigation,
// favorites, trips and AI settings. Shared by the phone UI and CarPlay.

import Combine
import CoreLocation
import Foundation

final class NavigationStore: NSObject, ObservableObject {
    static let shared = NavigationStore()

    // MARK: - Location

    @Published private(set) var userLocation: CLLocationCoordinate2D?
    @Published private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published private(set) var locationError: String?

    // MARK: - Search

    @Published private(set) var searchResults: [Place] = []
    @Published private(set) var isSearching = false
    @Published private(set) var searchError: String?

    // MARK: - Route and navigation

    @Published private(set) var navigationState: NavigationState = .idle
    @Published private(set) var route: RoutePlan?
    @Published private(set) var currentStepIndex: Int = 0
    @Published private(set) var remainingDistance: Double = 0
    @Published private(set) var remainingTime: Double = 0
    @Published private(set) var offRoute = false
    @Published private(set) var statusMessage: String?

    // MARK: - Favorites and trips

    @Published private(set) var favorites: [Favorite] = []
    @Published private(set) var trips: [Trip] = []

    // MARK: - Settings

    @Published var voiceEnabled = true {
        didSet {
            SpeechService.shared.setEnabled(voiceEnabled)
            UserDefaults.standard.set(voiceEnabled, forKey: "wm_voice_enabled")
        }
    }

    @Published var aiSettings = AISettings() {
        didSet {
            saveAISettings()
        }
    }

    var currentStep: RouteStep? {
        guard let route = route, currentStepIndex >= 0, currentStepIndex < route.steps.count else {
            return nil
        }
        return route.steps[currentStepIndex]
    }

    var nextStep: RouteStep? {
        guard let route = route, currentStepIndex + 1 < route.steps.count else {
            return nil
        }
        return route.steps[currentStepIndex + 1]
    }

    /// Lane guidance for the upcoming maneuver, when the route data has it.
    var upcomingLanes: [Lane] {
        if let lanes = nextStep?.lanes, !lanes.isEmpty {
            return lanes
        }
        return currentStep?.lanes ?? []
    }

    private let locationManager = CLLocationManager()
    private var lastOffRouteCheck = Date.distantPast
    private var navigationStartDate: Date?

    private override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.distanceFilter = 5
        locationManager.activityType = .automotiveNavigation
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.pausesLocationUpdatesAutomatically = false
        voiceEnabled = UserDefaults.standard.object(forKey: "wm_voice_enabled") as? Bool ?? true
        SpeechService.shared.setEnabled(voiceEnabled)
        loadFavorites()
        loadTrips()
        loadAISettings()
    }

    // MARK: - Authorization

    func requestLocationPermission() {
        authorizationStatus = locationManager.authorizationStatus
        switch authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            locationManager.requestAlwaysAuthorization()
        default:
            break
        }
        locationManager.startUpdatingLocation()
    }

    // MARK: - Search

    func searchPlaces(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchResults = []
            return
        }
        isSearching = true
        searchError = nil
        NetworkService.shared.searchPlaces(query: trimmed) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isSearching = false
                switch result {
                case .success(let places):
                    self.searchResults = places
                    if places.isEmpty {
                        self.searchError = "没有找到相关地点，换个关键词试试"
                    }
                case .failure(let error):
                    self.searchResults = []
                    self.searchError = error.localizedDescription
                }
            }
        }
    }

    func clearSearch() {
        searchResults = []
        searchError = nil
    }

    // MARK: - Route planning

    func planRoute(to destination: Place) {
        guard let origin = userLocation else {
            statusMessage = "正在定位，请稍等几秒再试"
            return
        }
        navigationState = .planning
        statusMessage = nil
        NetworkService.shared.planRoute(from: origin, to: destination) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch result {
                case .success(var plan):
                    self.route = plan
                    self.currentStepIndex = 0
                    self.offRoute = false
                    self.navigationState = .routeReady
                    self.updateRemaining()
                    self.fetchTrafficLights(for: &plan)
                case .failure(let error):
                    self.navigationState = .idle
                    self.statusMessage = error.localizedDescription
                }
            }
        }
    }

    private func fetchTrafficLights(for plan: inout RoutePlan) {
        guard !plan.coordinates.isEmpty else { return }
        let lats = plan.coordinates.map { $0.latitude }
        let lngs = plan.coordinates.map { $0.longitude }
        guard let south = lats.min(), let north = lats.max(),
              let west = lngs.min(), let east = lngs.max() else {
            return
        }
        // Pad the box a little so lights right next to the road are caught.
        let pad = 0.005
        let bbox = (south: south - pad, west: west - pad, north: north + pad, east: east + pad)
        let destination = plan.destination
        NetworkService.shared.fetchTrafficLights(bbox: bbox) { [weak self] coords in
            DispatchQueue.main.async {
                guard let self = self, self.route?.destination.id == destination.id else { return }
                self.route?.trafficLights = coords
                self.route?.trafficLightsLoaded = true
                self.objectWillChange.send()
            }
        }
    }

    // MARK: - Navigation

    func startNavigation() {
        guard let route = route, !route.steps.isEmpty else { return }
        navigationState = .navigating
        currentStepIndex = 0
        offRoute = false
        navigationStartDate = Date()
        updateRemaining()
        if let first = route.steps.first {
            SpeechService.shared.speak(first.instruction)
        }
    }

    func stopNavigation(saveTrip: Bool = true) {
        if saveTrip, let route = route, navigationStartDate != nil {
            let trip = Trip(
                originName: "当前位置",
                destinationName: route.destination.name,
                distance: route.distance,
                duration: route.duration
            )
            trips.insert(trip, at: 0)
            saveTrips()
        }
        navigationState = .idle
        navigationStartDate = nil
        offRoute = false
        SpeechService.shared.stop()
    }

    func cancelRoute() {
        route = nil
        currentStepIndex = 0
        remainingDistance = 0
        remainingTime = 0
        offRoute = false
        navigationState = .idle
        navigationStartDate = nil
    }

    func replanRoute() {
        guard let destination = route?.destination else { return }
        offRoute = false
        planRoute(to: destination)
    }

    private func arrive() {
        navigationState = .arrived
        SpeechService.shared.speak("已到达目的地")
        if let route = route {
            let trip = Trip(
                originName: "当前位置",
                destinationName: route.destination.name,
                distance: route.distance,
                duration: route.duration
            )
            trips.insert(trip, at: 0)
            saveTrips()
        }
        navigationStartDate = nil
    }

    private func updateRemaining() {
        guard let route = route else {
            remainingDistance = 0
            remainingTime = 0
            return
        }
        guard let user = userLocation, currentStepIndex < route.steps.count else {
            remainingDistance = route.distance
            remainingTime = route.duration
            return
        }
        var distance: Double = 0
        var time: Double = 0
        for index in currentStepIndex..<route.steps.count {
            let step = route.steps[index]
            if index == currentStepIndex {
                let userLoc = CLLocation(latitude: user.latitude, longitude: user.longitude)
                let maneuverLoc = CLLocation(latitude: step.maneuverLocation.latitude, longitude: step.maneuverLocation.longitude)
                distance += userLoc.distance(from: maneuverLoc)
            } else {
                distance += step.distance
            }
            time += step.duration
        }
        remainingDistance = distance
        remainingTime = time
    }

    private func advanceStepsIfNeeded(user: CLLocationCoordinate2D) {
        guard navigationState == .navigating, let route = route else { return }
        let userLoc = CLLocation(latitude: user.latitude, longitude: user.longitude)

        // Arrival: close to the final destination.
        let destLoc = CLLocation(latitude: route.destination.coordinate.latitude, longitude: route.destination.coordinate.longitude)
        if userLoc.distance(from: destLoc) < 40 {
            arrive()
            return
        }

        // Advance when close to the next maneuver point.
        if currentStepIndex + 1 < route.steps.count {
            let next = route.steps[currentStepIndex + 1]
            let nextLoc = CLLocation(latitude: next.maneuverLocation.latitude, longitude: next.maneuverLocation.longitude)
            if userLoc.distance(from: nextLoc) < 45 {
                currentStepIndex += 1
                updateRemaining()
                SpeechService.shared.speak(next.instruction)
                return
            }
        }

        // Off-route check, throttled to once every 5 seconds.
        if Date().timeIntervalSince(lastOffRouteCheck) > 5 {
            lastOffRouteCheck = Date()
            let distanceToRoute = distanceToPolyline(user: user, coordinates: route.coordinates)
            let wasOffRoute = offRoute
            offRoute = distanceToRoute > 120
            if offRoute && !wasOffRoute {
                SpeechService.shared.speak("已偏离路线，请重新规划")
            }
        }
    }

    /// Shortest distance in meters from the user to the route polyline.
    private func distanceToPolyline(user: CLLocationCoordinate2D, coordinates: [CLLocationCoordinate2D]) -> Double {
        guard coordinates.count >= 2 else { return .greatestFiniteMagnitude }
        // Cheap equirectangular projection around the user, good enough
        // for a proximity check over short distances.
        let latScale = 111_320.0
        let lngScale = 111_320.0 * cos(user.latitude * .pi / 180)
        func project(_ c: CLLocationCoordinate2D) -> (x: Double, y: Double) {
            return ((c.longitude - user.longitude) * lngScale, (c.latitude - user.latitude) * latScale)
        }
        var best = Double.greatestFiniteMagnitude
        for index in 0..<(coordinates.count - 1) {
            let a = project(coordinates[index])
            let b = project(coordinates[index + 1])
            let dx = b.x - a.x
            let dy = b.y - a.y
            let lengthSquared = dx * dx + dy * dy
            var t: Double = 0
            if lengthSquared > 0 {
                t = max(0, min(1, (-(a.x * dx) - a.y * dy) / lengthSquared))
            }
            let px = a.x + t * dx
            let py = a.y + t * dy
            let dist = (px * px + py * py).squareRoot()
            if dist < best {
                best = dist
            }
        }
        return best
    }

    // MARK: - Favorites

    func addFavorite(_ place: Place) {
        let favorite = Favorite(name: place.name, address: place.address, coordinate: place.coordinate)
        if favorites.contains(where: { $0.name == favorite.name }) {
            statusMessage = "已经收藏过了"
            return
        }
        favorites.append(favorite)
        saveFavorites()
        statusMessage = "已收藏 \(favorite.name)"
    }

    func removeFavorite(_ favorite: Favorite) {
        favorites.removeAll { $0.id == favorite.id }
        saveFavorites()
    }

    func isFavorite(_ place: Place) -> Bool {
        favorites.contains { $0.name == place.name }
    }

    // MARK: - Trips

    func clearTrips() {
        trips = []
        saveTrips()
    }

    func replaceTrips(_ newTrips: [Trip]) {
        trips = newTrips
        saveTrips()
    }

    // MARK: - Persistence

    private let favoritesKey = "wm_favorites_v1"
    private let tripsKey = "wm_trips_v1"
    private let aiSettingsKey = "wm_ai_settings_v1"

    private func loadFavorites() {
        guard let data = UserDefaults.standard.data(forKey: favoritesKey),
              let decoded = try? JSONDecoder().decode([Favorite].self, from: data) else {
            return
        }
        favorites = decoded
    }

    private func saveFavorites() {
        if let data = try? JSONEncoder().encode(favorites) {
            UserDefaults.standard.set(data, forKey: favoritesKey)
        }
    }

    private func loadTrips() {
        guard let data = UserDefaults.standard.data(forKey: tripsKey),
              let decoded = try? JSONDecoder().decode([Trip].self, from: data) else {
            return
        }
        trips = decoded
    }

    private func saveTrips() {
        if let data = try? JSONEncoder().encode(trips) {
            UserDefaults.standard.set(data, forKey: tripsKey)
        }
    }

    private func loadAISettings() {
        guard let data = UserDefaults.standard.data(forKey: aiSettingsKey),
              let decoded = try? JSONDecoder().decode(AISettings.self, from: data) else {
            return
        }
        aiSettings = decoded
    }

    private func saveAISettings() {
        if let data = try? JSONEncoder().encode(aiSettings) {
            UserDefaults.standard.set(data, forKey: aiSettingsKey)
        }
    }
}

// MARK: - CLLocationManagerDelegate

extension NavigationStore: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways {
            locationManager.startUpdatingLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        let coordinate = latest.coordinate
        guard coordinate.latitude != 0, coordinate.longitude != 0 else { return }
        userLocation = coordinate
        if navigationState == .navigating {
            advanceStepsIfNeeded(user: coordinate)
            updateRemaining()
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        locationError = "定位失败：\(error.localizedDescription)"
    }
}
