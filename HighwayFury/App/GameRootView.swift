import SceneKit
import SwiftUI

struct GameRootView: View {
    @StateObject private var model = GameViewModel()

    var body: some View {
        ZStack {
            SceneViewContainer(sceneView: model.sceneView)
                .ignoresSafeArea()

            GameHUDView(hud: model.hud)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
        }
        .background(Color.black)
        .onAppear {
            model.start()
        }
    }
}

struct SceneViewContainer: UIViewRepresentable {
    let sceneView: SCNView

    func makeUIView(context: Context) -> SCNView {
        sceneView
    }

    func updateUIView(_ uiView: SCNView, context: Context) { }
}
