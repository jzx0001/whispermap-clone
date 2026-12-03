// ContentView.swift
// Phone UI: map tab (search, route, navigation), favorites, trips,
// assistant and settings. Everything is native SwiftUI + MapKit.

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: NavigationStore

    var body: some View {
        TabView {
            MapScreen()
                .tabItem {
                    Label("地图", systemImage: "map")
                }
            FavoritesView()
                .tabItem {
                    Label("收藏", systemImage: "star")
                }
            TripsView()
                .tabItem {
                    Label("行程", systemImage: "clock")
                }
            AssistantView()
                .tabItem {
                    Label("小语", systemImage: "message")
                }
            SettingsView()
                .tabItem {
                    Label("设置", systemImage: "gear")
                }
        }
        .accentColor(.teal)
    }
}

// MARK: - Map screen

struct MapScreen: View {
    @EnvironmentObject private var store: NavigationStore
    @State private var query = ""
    @State private var showingSteps = false

    var body: some View {
        ZStack(alignment: .top) {
            MapView(store: store)
                .ignoresSafeArea()

            VStack(spacing: 8) {
                searchBar
                if !store.searchResults.isEmpty {
                    searchResults
                }
                if let error = store.searchError, store.searchResults.isEmpty {
                    Text(error)
                        .font(.footnote)
                        .foregroundColor(.white)
                        .padding(8)
                        .background(Color.black.opacity(0.7))
                        .cornerRadius(8)
                }
                if let message = store.statusMessage, store.searchResults.isEmpty {
                    Text(message)
                        .font(.footnote)
                        .foregroundColor(.white)
                        .padding(8)
                        .background(Color.black.opacity(0.7))
                        .cornerRadius(8)
                }
                Spacer()
                if store.navigationState == .planning {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("正在规划路线…")
                            .font(.subheadline)
                    }
                    .padding(12)
                    .background(Color(UIColor.systemBackground))
                    .cornerRadius(12)
                    .shadow(radius: 4)
                } else if store.navigationState == .navigating {
                    navigationBanner
                } else if store.navigationState == .routeReady, let route = store.route {
                    routeCard(route: route)
                } else if store.navigationState == .arrived {
                    arrivedCard
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
        }
        .sheet(isPresented: $showingSteps) {
            if let route = store.route {
                StepsListView(route: route)
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
            TextField("搜地点，例如：天安门", text: $query, onCommit: {
                store.searchPlaces(query: query)
            })
            .textFieldStyle(PlainTextFieldStyle())
            if !query.isEmpty {
                Button(action: {
                    query = ""
                    store.clearSearch()
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
            }
            Button("搜索") {
                store.searchPlaces(query: query)
            }
            .foregroundColor(.teal)
        }
        .padding(10)
        .background(Color(UIColor.systemBackground))
        .cornerRadius(12)
        .shadow(radius: 4)
    }

    private var searchResults: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(store.searchResults) { place in
                Button(action: {
                    query = place.name
                    store.clearSearch()
                    store.planRoute(to: place)
                }) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.name)
                            .font(.body)
                            .foregroundColor(.primary)
                        if !place.address.isEmpty {
                            Text(place.address)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                }
                Divider()
            }
        }
        .background(Color(UIColor.systemBackground))
        .cornerRadius(12)
        .shadow(radius: 4)
    }

    private func routeCard(route: RoutePlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(route.destination.name)
                        .font(.headline)
                    Text("\(Format.distance(route.distance)) · 约\(Format.duration(route.duration))")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button(action: {
                    store.addFavorite(route.destination)
                }) {
                    Image(systemName: store.isFavorite(route.destination) ? "star.fill" : "star")
                        .foregroundColor(.yellow)
                }
            }
            if route.trafficLightsLoaded {
                HStack(spacing: 4) {
                    Image(systemName: "light.max")
                    Text("前方红绿灯 \(route.trafficLights.count) 个")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }
            HStack(spacing: 12) {
                Button("开始导航") {
                    store.startNavigation()
                }
                .font(.headline)
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.teal)
                .cornerRadius(10)
                Button("步骤") {
                    showingSteps = true
                }
                .font(.headline)
                .padding(.vertical, 12)
                .padding(.horizontal, 16)
                .background(Color(UIColor.secondarySystemBackground))
                .cornerRadius(10)
                Button("取消") {
                    store.cancelRoute()
                }
                .font(.headline)
                .foregroundColor(.red)
                .padding(.vertical, 12)
                .padding(.horizontal, 8)
            }
        }
        .padding(14)
        .background(Color(UIColor.systemBackground))
        .cornerRadius(16)
        .shadow(radius: 6)
    }

    private var navigationBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            if store.offRoute {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                    Text("已偏离路线")
                        .font(.headline)
                    Spacer()
                    Button("重新规划") {
                        store.replanRoute()
                    }
                    .foregroundColor(.teal)
                }
            }
            if let step = store.currentStep {
                HStack(spacing: 10) {
                    Image(systemName: step.symbolName)
                        .font(.title2)
                        .foregroundColor(.teal)
                    Text(step.instruction)
                        .font(.headline)
                        .lineLimit(2)
                    Spacer()
                }
                if let next = store.nextStep {
                    HStack(spacing: 6) {
                        Image(systemName: next.symbolName)
                            .foregroundColor(.secondary)
                        Text("然后：\(next.instruction)")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            if !store.upcomingLanes.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 12) {
                        ForEach(Array(store.upcomingLanes.enumerated()), id: \.offset) { _, lane in
                            Image(systemName: NetworkService.laneSymbol(lane.indications.first ?? "straight"))
                                .font(.title3)
                                .foregroundColor(lane.valid ? .teal : .secondary)
                                .opacity(lane.valid ? 1.0 : 0.35)
                        }
                    }
                    Text("车道提示来自路线数据，仅供参考")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            HStack {
                Text("剩余 \(Format.distance(store.remainingDistance)) · \(Format.duration(store.remainingTime))")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                if let route = store.route, route.trafficLightsLoaded {
                    Label("\(route.trafficLights.count) 个红绿灯", systemImage: "light.max")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                Button("结束") {
                    store.stopNavigation()
                }
                .font(.headline)
                .foregroundColor(.red)
            }
        }
        .padding(14)
        .background(Color(UIColor.systemBackground))
        .cornerRadius(16)
        .shadow(radius: 6)
    }

    private var arrivedCard: some View {
        VStack(spacing: 8) {
            Text("已到达目的地")
                .font(.headline)
            Button("完成") {
                store.cancelRoute()
            }
            .font(.headline)
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color.teal)
            .cornerRadius(10)
        }
        .padding(14)
        .background(Color(UIColor.systemBackground))
        .cornerRadius(16)
        .shadow(radius: 6)
    }
}

// MARK: - Steps list

struct StepsListView: View {
    let route: RoutePlan

    var body: some View {
        NavigationView {
            List {
                ForEach(route.steps) { step in
                    HStack(spacing: 10) {
                        Image(systemName: step.symbolName)
                            .foregroundColor(.teal)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.instruction)
                                .font(.body)
                            Text("\(Format.distance(step.distance)) · \(Format.duration(step.duration))")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("路线步骤")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Favorites

struct FavoritesView: View {
    @EnvironmentObject private var store: NavigationStore

    var body: some View {
        NavigationView {
            Group {
                if store.favorites.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "star")
                            .font(.largeTitle)
                            .foregroundColor(.secondary)
                        Text("还没有收藏地点")
                            .foregroundColor(.secondary)
                        Text("在地图上搜到地点后点星星收藏")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                } else {
                    List {
                        ForEach(store.favorites) { favorite in
                            Button(action: {
                                store.planRoute(to: favorite.asPlace)
                            }) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(favorite.name)
                                        .foregroundColor(.primary)
                                    if !favorite.address.isEmpty {
                                        Text(favorite.address)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                        }
                        .onDelete { indexSet in
                            for index in indexSet {
                                store.removeFavorite(store.favorites[index])
                            }
                        }
                    }
                }
            }
            .navigationTitle("收藏")
        }
    }
}

// MARK: - Trips

struct TripsView: View {
    @EnvironmentObject private var store: NavigationStore

    var body: some View {
        NavigationView {
            Group {
                if store.trips.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "clock")
                            .font(.largeTitle)
                            .foregroundColor(.secondary)
                        Text("还没有行程记录")
                            .foregroundColor(.secondary)
                        Text("完成一次导航后会自动记在这里")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                } else {
                    List {
                        ForEach(store.trips) { trip in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(trip.originName) → \(trip.destinationName)")
                                    .font(.body)
                                Text("\(Format.date(trip.date)) · \(Format.distance(trip.distance)) · \(Format.duration(trip.duration))")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .onDelete { indexSet in
                            // Trips are append-only history; delete clears the row.
                            var trips = store.trips
                            trips.remove(atOffsets: indexSet)
                            store.replaceTrips(trips)
                        }
                    }
                }
            }
            .navigationTitle("行程")
            .toolbar {
                if !store.trips.isEmpty {
                    Button("清空") {
                        store.clearTrips()
                    }
                }
            }
        }
    }
}
