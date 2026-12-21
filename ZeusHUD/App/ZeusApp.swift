import SwiftUI

@main
struct ZeusApp: App {
    @StateObject private var watch = WatchManager()
    @AppStorage("zeus.heartStyle") private var styleRaw = HeartStyle.holo.rawValue

    var body: some Scene {
        WindowGroup {
            let style = HeartStyle(rawValue: styleRaw) ?? .holo
            ContentView(style: Binding(get: { style }, set: { styleRaw = $0.rawValue }))
                .environmentObject(watch)
                .environment(\.palette, Palette(style: style))
                .preferredColorScheme(.dark)
                .tint(Color(hex: style.c))
        }
    }
}
