// MapView.swift
// SwiftUI wrapper around MKMapView: user location, route polyline,
// destination pin and traffic-light pins. Pure MapKit, no web view.

import MapKit
import SwiftUI

struct MapView: UIViewRepresentable {
    @ObservedObject var store: NavigationStore

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        mapView.showsUserLocation = true
        mapView.showsCompass = true
        mapView.showsScale = true
        mapView.mapType = .standard
        if let user = store.userLocation {
            let region = MKCoordinateRegion(center: user, latitudinalMeters: 3000, longitudinalMeters: 3000)
            mapView.setRegion(region, animated: false)
        } else {
            // Default view: Beijing, until the first location fix arrives.
            let beijing = CLLocationCoordinate2D(latitude: 39.9042, longitude: 116.4074)
            let region = MKCoordinateRegion(center: beijing, latitudinalMeters: 20000, longitudinalMeters: 20000)
            mapView.setRegion(region, animated: false)
        }
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        // Follow the user while navigating.
        if store.navigationState == .navigating {
            mapView.userTrackingMode = .followWithHeading
        } else {
            mapView.userTrackingMode = .none
        }

        // Route overlays and pins only change when the route changes;
        // location updates arrive about once a second and must not
        // rebuild them every time.
        let routeKey = routeRenderKey
        if context.coordinator.lastRouteKey != routeKey {
            context.coordinator.lastRouteKey = routeKey
            rebuildRouteOverlays(mapView)
            if store.navigationState == .routeReady, let route = store.route, route.coordinates.count >= 2 {
                let polyline = makePolyline(route.coordinates)
                let rect = polyline.boundingMapRect
                let insets = UIEdgeInsets(top: 120, left: 40, bottom: 320, right: 40)
                mapView.setVisibleMapRect(rect, edgePadding: insets, animated: true)
            }
        }
    }

    private var routeRenderKey: String {
        guard let route = store.route else { return "none" }
        return "\(route.destination.name)-\(route.coordinates.count)-\(route.trafficLights.count)-\(route.trafficLightsLoaded)"
    }

    private func makePolyline(_ coordinates: [CLLocationCoordinate2D]) -> MKPolyline {
        return coordinates.withUnsafeBufferPointer { buffer in
            MKPolyline(coordinates: buffer.baseAddress!, count: coordinates.count)
        }
    }

    private func rebuildRouteOverlays(_ mapView: MKMapView) {
        for overlay in mapView.overlays.compactMap({ $0 as? MKPolyline }) {
            mapView.removeOverlay(overlay)
        }
        for pin in mapView.annotations.compactMap({ $0 as? DestinationAnnotation }) {
            mapView.removeAnnotation(pin)
        }
        for pin in mapView.annotations.compactMap({ $0 as? TrafficLightAnnotation }) {
            mapView.removeAnnotation(pin)
        }
        guard let route = store.route, route.coordinates.count >= 2 else { return }
        mapView.addOverlay(makePolyline(route.coordinates))
        mapView.addAnnotation(DestinationAnnotation(coordinate: route.destination.coordinate, title: route.destination.name))
        if route.trafficLightsLoaded, route.trafficLights.count <= 30 {
            for coord in route.trafficLights {
                mapView.addAnnotation(TrafficLightAnnotation(coordinate: coord))
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var lastRouteKey = ""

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
                view?.canShowCallout = true
                return view
            }
            if let light = annotation as? TrafficLightAnnotation {
                let identifier = "trafficLight"
                var view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? MKMarkerAnnotationView
                if view == nil {
                    view = MKMarkerAnnotationView(annotation: light, reuseIdentifier: identifier)
                }
                view?.annotation = light
                view?.glyphText = "灯"
                view?.markerTintColor = UIColor.systemOrange
                view?.displayPriority = .defaultLow
                return view
            }
            return nil
        }
    }
}

final class DestinationAnnotation: NSObject, MKAnnotation {
    let coordinate: CLLocationCoordinate2D
    let title: String?

    init(coordinate: CLLocationCoordinate2D, title: String) {
        self.coordinate = coordinate
        self.title = title
    }
}

final class TrafficLightAnnotation: NSObject, MKAnnotation {
    let coordinate: CLLocationCoordinate2D
    let title: String? = "红绿灯"

    init(coordinate: CLLocationCoordinate2D) {
        self.coordinate = coordinate
    }
}
