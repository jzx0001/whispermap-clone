// CarPlaySceneDelegate.swift
// CarPlay scene lifecycle and navigation session. The phone app and the
// car share one NavigationStore, so guidance, voice and progress stay
// in sync. Only CarPlay templates are used on the car screen; the map
// itself is drawn by CarPlayMapViewController inside the CPWindow.
//
// NOTE: showing this on a real car also requires the Apple-granted
// CarPlay entitlement (com.apple.developer.carplay-maps) inside the
// signing provisioning profile. Without it the car will not list the
// app at all. The simulator does not enforce that check.

import CarPlay
import Combine
import MapKit
import UIKit

final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private let store = NavigationStore.shared

    private var interfaceController: CPInterfaceController?
    private var carWindow: CPWindow?
    private var mapTemplate: CPMapTemplate?
    private var carMapViewController: CarPlayMapViewController?
    private var navigationSession: CPNavigationSession?
    private var currentTrip: CPTrip?
    private var currentRouteChoice: CPRouteChoice?
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Scene connect / disconnect

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene, didConnect interfaceController: CPInterfaceController) {
        connect(interfaceController: interfaceController, window: nil)
    }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene, didConnect interfaceController: CPInterfaceController, to window: CPWindow) {
        connect(interfaceController: interfaceController, window: window)
    }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene, didDisconnect interfaceController: CPInterfaceController) {
        disconnect()
    }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene, didDisconnectInterfaceController interfaceController: CPInterfaceController) {
        disconnect()
    }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene, didDisconnect interfaceController: CPInterfaceController, from window: CPWindow) {
        disconnect()
    }

    private func connect(interfaceController: CPInterfaceController, window: CPWindow?) {
        if self.interfaceController == nil {
            self.interfaceController = interfaceController
            let template = CPMapTemplate()
            template.mapDelegate = self
            self.mapTemplate = template
            updateBarButtons()
            let recenterButton = CPMapButton { [weak self] _ in
                self?.carMapViewController?.recenter()
            }
            recenterButton.image = UIImage(systemName: "location.fill")
            template.mapButtons = [recenterButton]
            interfaceController.setRootTemplate(template, animated: true, completion: nil)
            subscribeToStore()
        }
        if let window = window, carWindow == nil {
            carWindow = window
            let mapViewController = CarPlayMapViewController(store: store)
            carMapViewController = mapViewController
            window.rootViewController = mapViewController
        }
    }

    private func disconnect() {
        if let session = navigationSession {
            session.cancelTrip()
            navigationSession = nil
        }
        cancellables.removeAll()
        currentTrip = nil
        currentRouteChoice = nil
        carMapViewController = nil
        carWindow = nil
        mapTemplate = nil
        interfaceController = nil
    }

    // MARK: - Store observation

    private func subscribeToStore() {
        store.$navigationState
            .sink { [weak self] state in
                self?.navigationStateChanged(state)
            }
            .store(in: &cancellables)
        store.$currentStepIndex
            .sink { [weak self] _ in
                self?.refreshManeuvers()
            }
            .store(in: &cancellables)
        store.$route
            .sink { [weak self] _ in
                self?.routeChanged()
            }
            .store(in: &cancellables)
        store.$voiceEnabled
            .sink { [weak self] _ in
                self?.updateBarButtons()
            }
            .store(in: &cancellables)
    }

    private func navigationStateChanged(_ state: NavigationState) {
        guard mapTemplate != nil else { return }
        switch state {
        case .navigating:
            startCarPlayNavigation()
        case .arrived:
            if let session = navigationSession {
                session.finishTrip()
                navigationSession = nil
            }
            mapTemplate?.hideTripPreviews()
            currentTrip = nil
            currentRouteChoice = nil
        case .idle:
            if let session = navigationSession {
                session.cancelTrip()
                navigationSession = nil
            }
            mapTemplate?.hideTripPreviews()
            currentTrip = nil
            currentRouteChoice = nil
        default:
            break
        }
    }

    private func routeChanged() {
        guard mapTemplate != nil else { return }
        guard store.navigationState == .routeReady, let route = store.route else { return }
        showTripPreview(for: route)
    }

    // MARK: - Trip preview and navigation session

    private func buildTrip(for route: RoutePlan) -> (CPTrip, CPRouteChoice) {
        let origin = MKMapItem.forCurrentLocation()
        let destinationItem = MKMapItem(placemark: MKPlacemark(coordinate: route.destination.coordinate))
        destinationItem.name = route.destination.name
        let summary = "最快路线"
        let detail = "约\(Format.duration(route.duration)) · \(Format.distance(route.distance))"
        let choice = CPRouteChoice(
            summaryVariants: [summary],
            additionalInformationVariants: [detail],
            selectionSummaryVariants: [Format.duration(route.duration)]
        )
        let trip = CPTrip(origin: origin, destination: destinationItem, routeChoices: [choice])
        return (trip, choice)
    }

    private func showTripPreview(for route: RoutePlan) {
        guard let mapTemplate = mapTemplate else { return }
        let (trip, choice) = buildTrip(for: route)
        currentTrip = trip
        currentRouteChoice = choice
        mapTemplate.showTripPreviews([trip], textConfiguration: nil)
        let estimates = CPTravelEstimates(
            distanceRemaining: Measurement(value: route.distance, unit: .meters),
            timeRemaining: route.duration
        )
        mapTemplate.updateTravelEstimates(estimates, forTrip: trip)
    }

    private func startCarPlayNavigation() {
        guard let mapTemplate = mapTemplate, let route = store.route else { return }
        if navigationSession != nil {
            refreshManeuvers()
            return
        }
        let trip: CPTrip
        if let existing = currentTrip {
            trip = existing
        } else {
            let built = buildTrip(for: route)
            trip = built.0
            currentTrip = trip
            currentRouteChoice = built.1
        }
        mapTemplate.hideTripPreviews()
        let session = mapTemplate.startNavigationSession(for: trip)
        navigationSession = session
        refreshManeuvers()
    }

    private func refreshManeuvers() {
        guard let session = navigationSession, let route = store.route else { return }
        var maneuvers: [CPManeuver] = []
        let startIndex = max(0, store.currentStepIndex)
        let endIndex = min(route.steps.count, startIndex + 2)
        if startIndex < endIndex {
            for index in startIndex..<endIndex {
                let step = route.steps[index]
                let maneuver = CPManeuver()
                maneuver.instructionVariants = [step.instruction]
                maneuver.initialTravelEstimates = CPTravelEstimates(
                    distanceRemaining: Measurement(value: step.distance, unit: .meters),
                    timeRemaining: step.duration
                )
                maneuver.symbolImage = UIImage(systemName: step.symbolName)
                maneuvers.append(maneuver)
            }
        }
        session.upcomingManeuvers = maneuvers
        if let first = maneuvers.first {
            let estimates = CPTravelEstimates(
                distanceRemaining: Measurement(value: store.remainingDistance, unit: .meters),
                timeRemaining: store.remainingTime
            )
            session.updateEstimates(estimates, for: first)
        }
        if let roadName = store.currentStep?.roadName, !roadName.isEmpty {
            if #available(iOS 17.4, *) {
                session.currentRoadNameVariants = [roadName]
            }
        }
    }

    private func updateBarButtons() {
        guard let mapTemplate = mapTemplate else { return }
        let voiceButton = CPBarButton(title: store.voiceEnabled ? "语音开" : "语音关") { [weak self] _ in
            guard let self = self else { return }
            self.store.voiceEnabled.toggle()
        }
        let endButton = CPBarButton(title: "结束导航") { [weak self] _ in
            self?.store.stopNavigation()
        }
        mapTemplate.leadingNavigationBarButtons = [voiceButton]
        mapTemplate.trailingNavigationBarButtons = [endButton]
    }
}

// MARK: - CPMapTemplateDelegate

extension CarPlaySceneDelegate: CPMapTemplateDelegate {
    func mapTemplate(_ mapTemplate: CPMapTemplate, selectedPreviewFor trip: CPTrip, using routeChoice: CPRouteChoice) {
        currentTrip = trip
        currentRouteChoice = routeChoice
    }

    func mapTemplate(_ mapTemplate: CPMapTemplate, startedTrip trip: CPTrip, using routeChoice: CPRouteChoice) {
        currentTrip = trip
        currentRouteChoice = routeChoice
        mapTemplate.hideTripPreviews()
        if store.navigationState == .routeReady {
            store.startNavigation()
        }
        startCarPlayNavigation()
    }

    func mapTemplateDidCancelNavigation(_ mapTemplate: CPMapTemplate) {
        store.stopNavigation()
    }
}
