import Foundation
import simd

struct PlayerInput {
    var throttle: Float
    var brake: Float
    var steering: Float
    var boost: Bool
    var attackLeft: Bool
    var attackRight: Bool

    static let neutral = PlayerInput(
        throttle: 1,
        brake: 0,
        steering: 0,
        boost: false,
        attackLeft: false,
        attackRight: false
    )
}

struct PlayerTagComponent: Component { }

struct MovementComponent: Component {
    var position: SIMD3<Float>
    var velocity: SIMD3<Float>
    var forwardSpeed: Float
    var lateralVelocity: Float
    var yaw: Float
    var lean: Float
}

struct BoostComponent: Component {
    var energy: Float = 1
    var isActive: Bool = false
    var remainingTime: Float = 0
    var cooldown: Float = 0
}

struct BikeHandling {
    var maxSpeed: Float = 72
    var acceleration: Float = 30
    var braking: Float = 48
    var drag: Float = 0.025
    var steerStrength: Float = 2.25
    var lateralGrip: Float = 7.4
    var maxLean: Float = 0.42
    var boostMultiplier: Float = 1.28
    var boostDuration: Float = 1.35
    var boostCooldown: Float = 3.8
}

final class PlayerBikeController: GameSystem {
    private let inputProvider: () -> PlayerInput
    private let handling = BikeHandling()
    private let weather: WeatherSystem

    init(inputProvider: @escaping () -> PlayerInput, weather: WeatherSystem) {
        self.inputProvider = inputProvider
        self.weather = weather
    }

    func update(world: World, time: GameTime) {
        let input = inputProvider()
        for (entity, _) in world.entitiesWith(PlayerTagComponent.self) {
            updateBike(entity: entity, world: world, input: input, dt: time.deltaTime)
        }
    }

    private func updateBike(entity: Entity, world: World, input: PlayerInput, dt: Float) {
        guard var movement = world.component(of: MovementComponent.self, for: entity) else { return }
        var boost = world.component(of: BoostComponent.self, for: entity) ?? BoostComponent()

        updateBoost(&boost, input: input, dt: dt)

        let boostScale = boost.isActive ? handling.boostMultiplier : 1
        let targetMaxSpeed = handling.maxSpeed * boostScale
        let grip = weather.gripMultiplier

        movement.forwardSpeed += input.throttle * handling.acceleration * dt
        movement.forwardSpeed -= input.brake * handling.braking * grip * dt
        movement.forwardSpeed -= movement.forwardSpeed * movement.forwardSpeed * handling.drag * dt
        movement.forwardSpeed = clamp(movement.forwardSpeed, 0, targetMaxSpeed)

        let speedRatio = movement.forwardSpeed / handling.maxSpeed
        let steer = input.steering * handling.steerStrength * (0.30 + speedRatio * 0.70)
        movement.yaw += steer * dt

        let desiredLateral = input.steering * movement.forwardSpeed * 0.28
        movement.lateralVelocity = lerp(
            movement.lateralVelocity,
            desiredLateral,
            1 - exp(-handling.lateralGrip * grip * dt)
        )

        let forward = SIMD3<Float>(sin(movement.yaw), 0, cos(movement.yaw))
        let right = SIMD3<Float>(cos(movement.yaw), 0, -sin(movement.yaw))
        movement.position += forward * movement.forwardSpeed * dt
        movement.position += right * movement.lateralVelocity * dt
        movement.position.x = clamp(movement.position.x, -7.2, 7.2)

        let targetLean = -input.steering * handling.maxLean * speedRatio
        movement.lean = lerp(movement.lean, targetLean, 1 - exp(-8 * dt))

        world.add(movement, to: entity)
        world.add(boost, to: entity)
    }

    private func updateBoost(_ boost: inout BoostComponent, input: PlayerInput, dt: Float) {
        boost.cooldown = max(0, boost.cooldown - dt)

        if input.boost, boost.cooldown <= 0, boost.energy > 0.35, !boost.isActive {
            boost.isActive = true
            boost.remainingTime = handling.boostDuration
            boost.cooldown = handling.boostCooldown
        }

        if boost.isActive {
            boost.remainingTime -= dt
            boost.energy -= dt * 0.45
            if boost.remainingTime <= 0 || boost.energy <= 0 {
                boost.isActive = false
            }
        } else {
            boost.energy = min(1, boost.energy + dt * 0.14)
        }
    }
}
