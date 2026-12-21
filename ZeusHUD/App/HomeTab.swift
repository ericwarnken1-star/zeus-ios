import SwiftUI

// MARK: - Mehr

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
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Mehr").font(.system(size: TextScale.f * 28, weight: .bold, design: .rounded)).foregroundColor(Palette.text).padding(.top, 6)
                        ForEach([Dest.fAuswertung, .fTraining, .fWohl, .fFreunde, .fMehr]) { f in
                            Text(f.title).font(.system(size: TextScale.f * 17, weight: .bold, design: .rounded)).foregroundColor(Palette.text)
                            TileGrid(items: f.children.filter { $0 != .alle })
                        }
                    }
                    .padding(16).padding(.bottom, 60)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Dest.self) { DestView(dest: $0, style: $style).environmentObject(w).environment(\.palette, pal) }
        }
    }
}
