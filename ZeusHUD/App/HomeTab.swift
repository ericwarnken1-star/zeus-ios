import SwiftUI

// MARK: - Mehr (das Menü selbst steht in MenuWheel.swift)

struct MoreTab: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Binding var style: HeartStyle
    @ObservedObject private var router = Router.shared

    init(style: Binding<HeartStyle>) { _style = style }

    var body: some View {
        NavigationStack(path: $router.morePath) {
            ZStack {
                HUDBackground()
                PhotoBackdrop(photo: .mehr)
                MenuView()
            }
            .clockVeil()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Dest.self) { DestView(dest: $0, style: $style).modifier(AboveBar()).environmentObject(w).environment(\.palette, pal) }
        }
    }
}
