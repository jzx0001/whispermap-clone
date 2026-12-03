// CarPlayMapViewController.swift
// The map drawn inside the CarPlay window (CPWindow). CarPlay only lets
// navigation apps draw map content here; all buttons, banners and lists
// must come from CarPlay templates, never from this view.

import Combine
import MapKit
import UIKit

final class CarPlayMapViewController: UIViewController {
    private let store: NavigationStore
    private let mapView = MKMapView()
    private var cancellables = Set<AnyCancellable>()
    private var lastRouteKey = ""

    init(store: NavigationStore) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        mapView.delegate = self
        mapView.showsUserLocation = true
        mapView.showsCompass = false
        mapView.mapType = .standard
        mapView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(mapView)
        NSLayoutConstraint.activate([
            mapView.topAnchor.constraint(equalTo: view.topAnchor),
            mapView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            mapView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            mapView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        if let user = store.userLocation {
            let region = MKCoordinateRegion(center: user, latitudinalMeters: 3000, longitudinalMeters: 3000)
            mapView.setRegion(region, animated: false)
        }

        // Mirror the phone's route and navigation state onto the car map.
        store.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.refresh()
            }
            .store(in: &cancellables)
        refresh()
    }

    /// Centers the car map on the user's current location.
    func recenter() {
        guard let user = store.userLocation else { return }
        let region = MKCoordinateRegion(center: user, latitudinalMeters: 2000, longitudinalMeters: 2000)
        mapView.setRegion(region, animated: true)
    }

    private func refresh() {
        if store.navigationState == .navigating {
            mapView.userTrackingMode = .followWithHeading
        } else {
            mapView.userTrackingMode = .none
        }
        let routeKey: String
        if let route = store.route {
            routeKey = "\(route.destination.name)-\(route.coordinates.count)-\(route.trafficLights.count)-\(route.trafficLightsLoaded)"
        } else {
            routeKey = "none"
        }
        guard routeKey != lastRouteKey else { return }
        lastRouteKey = routeKey
        for overlay in mapView.overlays.compactMap({ $0 as? MKPolyline }) {
            mapView.removeOverlay(overlay)
        }
        for pin in mapView.annotations.compactMap({ $0 as? DestinationAnnotation }) {
            mapView.removeAnnotation(pin)
        }
        guard let route = store.route, route.coordinates.count >= 2 else { return }
        let polyline = route.coordinates.withUnsafeBufferPointer { buffer in
            MKPolyline(coordinates: buffer.baseAddress!, count: route.coordinates.count)
        }
        mapView.addOverlay(polyline)
        mapView.addAnnotation(DestinationAnnotation(coordinate: route.destination.coordinate, title: route.destination.name))
        let rect = polyline.boundingMapRect
        mapView.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 60, left: 60, bottom: 60, right: 60), animated: true)
    }
}

extension CarPlayMapViewController: MKMapViewDelegate {
    func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
        if let polyline = overlay as? MKPolyline {
            let renderer = MKPolylineRenderer(polyline: polyline)
            renderer.strokeColor = UIColor.systemTeal
            renderer.lineWidth = 6
            renderer.lineJoin = .round
            renderer.lineCap = .round
            return renderer
        }
        return MKOverlayRenderer(overlay: overlay)
    }

    func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
        if annotation is MKUserLocation {
            return nil
        }
        if let dest = annotation as? DestinationAnnotation {
            let identifier = "destination"
            var view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? MKMarkerAnnotationView
            if view == nil {
                view = MKMarkerAnnotationView(annotation: dest, reuseIdentifier: identifier)
            }
            view?.annotation = dest
            view?.glyphText = "终"
            view?.markerTintColor = UIColor.systemRed
            return view
        }
        return nil
    }
}
