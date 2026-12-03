// App.swift
// SwiftUI entry point. The whole app is native: MapKit, CoreLocation,
// AVFoundation and CarPlay. No web view, no subscription, no paywall.

import SwiftUI

@main
struct WhisperMapCloneApp: App {
    @StateObject private var store = NavigationStore.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .ignoresSafeArea()
                .onAppear {
                    store.requestLocationPermission()
                }
        }
    }
}
