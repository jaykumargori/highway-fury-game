import SceneKit
import simd

final class CameraRig: GameSystem {
    let cameraNode = SCNNode()
    private var smoothedPosition = SIMD3<Float>(0, 4, -10)
    private var shakeOffset = SIMD3<Float>.zero
    private var shakeTime: Float = 0
    private var shakeIntensity: Float = 0

    init(scene: SCNScene) {
        let camera = SCNCamera()
        camera.fieldOfView = 68
        camera.zNear = 0.1
        camera.zFar = 650
        cameraNode.camera = camera
        scene.rootNode.addChildNode(cameraNode)
    }

    func update(world: World, time: GameTime) {
        guard let player = world.entitiesWith(PlayerTagComponent.self).first?.0,
              let target = world.component(of: MovementComponent.self, for: player)
        else { return }

        let speedRatio = clamp(target.forwardSpeed / 72, 0, 1)
        let forward = SIMD3<Float>(sin(target.yaw), 0, cos(target.yaw))
        let right = SIMD3<Float>(cos(target.yaw), 0, -sin(target.yaw))

        let distance = lerp(8.5, 12.8, speedRatio)
        let height = lerp(3.1, 4.35, speedRatio)
        let lookAhead = forward * lerp(5, 13, speedRatio)
        let turnOffset = right * target.lateralVelocity * 0.06

        let desired = target.position - forward * distance + SIMD3<Float>(0, height, 0) + turnOffset
        smoothedPosition += (desired - smoothedPosition) * (1 - exp(-7.5 * time.deltaTime))

        updateShake(dt: time.deltaTime)
        cameraNode.simdPosition = smoothedPosition + shakeOffset
        cameraNode.simdLook(at: target.position + lookAhead + SIMD3<Float>(0, 1.3, 0))
        cameraNode.camera?.fieldOfView = CGFloat(lerp(66, 82, speedRatio))
    }

    func shake(intensity: Float, duration: Float) {
        shakeIntensity = max(shakeIntensity, intensity)
        shakeTime = max(shakeTime, duration)
    }

    private func updateShake(dt: Float) {
        guard shakeTime > 0 else {
            shakeOffset = .zero
            return
        }
        shakeTime -= dt
        let decay = max(shakeTime, 0)
        shakeOffset = SIMD3<Float>(
            Float.random(in: -1...1),
            Float.random(in: -1...1),
            Float.random(in: -1...1)
        ) * shakeIntensity * decay
        shakeIntensity *= 0.92
    }
}
