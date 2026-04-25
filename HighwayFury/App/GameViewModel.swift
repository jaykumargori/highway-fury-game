import Combine
import SceneKit
import SwiftUI

@MainActor
final class GameViewModel: ObservableObject {
    let sceneView = SCNView(frame: .zero)
    let hud = HUDState()

    private let input = TouchInputModel()
    private lazy var coordinator = GameSceneCoordinator(
        hud: hud,
        inputProvider: { [weak input] in input?.snapshot ?? .neutral }
    )

    func start() {
        configureInputGestures()
        coordinator.configure(sceneView: sceneView)
    }

    private func configureInputGestures() {
        sceneView.isMultipleTouchEnabled = true

        let pan = UIPanGestureRecognizer(target: input, action: #selector(TouchInputModel.handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        sceneView.addGestureRecognizer(pan)

        let tap = UITapGestureRecognizer(target: input, action: #selector(TouchInputModel.handleTap(_:)))
        tap.numberOfTapsRequired = 1
        sceneView.addGestureRecognizer(tap)

        let doubleTap = UITapGestureRecognizer(target: input, action: #selector(TouchInputModel.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        tap.require(toFail: doubleTap)
        sceneView.addGestureRecognizer(doubleTap)
    }
}

final class TouchInputModel: NSObject {
    private(set) var snapshot = PlayerInput.neutral

    @objc func handlePan(_ recognizer: UIPanGestureRecognizer) {
        let view = recognizer.view
        let translation = recognizer.translation(in: view)
        let y = Float(translation.y)

        snapshot.steering = clamp(Float(translation.x) / 140, -1, 1)
        snapshot.throttle = y < 80 ? 1 : 0.35
        snapshot.brake = y > 90 ? clamp((y - 90) / 110, 0, 1) : 0

        if recognizer.state == .ended || recognizer.state == .cancelled {
            snapshot.steering = 0
            snapshot.throttle = 1
            snapshot.brake = 0
        }
    }

    @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
        let location = recognizer.location(in: recognizer.view)
        let width = recognizer.view?.bounds.width ?? 1
        snapshot.attackLeft = location.x < width * 0.5
        snapshot.attackRight = !snapshot.attackLeft

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            self?.snapshot.attackLeft = false
            self?.snapshot.attackRight = false
        }
    }

    @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
        snapshot.boost = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            self?.snapshot.boost = false
        }
    }
}
