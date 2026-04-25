import UIKit
import simd

struct TrafficVehicleComponent: Component {
    var lane: Int
    var speed: Float
    var targetLane: Int
    var laneChangeProgress: Float
    var isActive: Bool
}

struct CollisionBoundsComponent: Component {
    var halfExtents: SIMD3<Float>
    var category: CollisionCategory
}

enum CollisionCategory {
    case player
    case enemyBike
    case traffic
    case police
    case world
}

final class TrafficVehicleSystem: GameSystem {
    private let laneSystem: LaneSystem
    private let maxActive = 18

    init(laneSystem: LaneSystem) {
        self.laneSystem = laneSystem
    }

    func update(world: World, time: GameTime) {
        guard let player = world.entitiesWith(PlayerTagComponent.self).first,
              let playerMove = world.component(of: MovementComponent.self, for: player.0)
        else { return }

        updateTraffic(world: world, player: playerMove, dt: time.deltaTime)
        spawnIfNeeded(world: world, player: playerMove)
    }

    private func updateTraffic(world: World, player: MovementComponent, dt: Float) {
        for (entity, traffic) in world.entitiesWith(TrafficVehicleComponent.self) {
            var traffic = traffic

            world.update(MovementComponent.self, for: entity) { movement in
                movement.position.z += traffic.speed * dt
                if traffic.isActive && Float.random(in: 0...1) < 0.0015 {
                    let dir = Bool.random() ? 1 : -1
                    traffic.targetLane = max(0, min(self.laneSystem.laneCount - 1, traffic.lane + dir))
                    traffic.laneChangeProgress = 0
                }

                let currentX = self.laneSystem.xPosition(forLane: traffic.lane)
                let targetX = self.laneSystem.xPosition(forLane: traffic.targetLane)
                traffic.laneChangeProgress = min(1, traffic.laneChangeProgress + dt * 0.62)
                movement.position.x = lerp(currentX, targetX, smoothstep(traffic.laneChangeProgress))

                if traffic.laneChangeProgress >= 1 {
                    traffic.lane = traffic.targetLane
                }

                if movement.position.z < player.position.z - 70 {
                    traffic.isActive = false
                }
            }

            world.add(traffic, to: entity)
        }
    }

    private func spawnIfNeeded(world: World, player: MovementComponent) {
        let active = world.entitiesWith(TrafficVehicleComponent.self).filter { $0.1.isActive }.count
        guard active < maxActive else { return }

        if let reusable = world.entitiesWith(TrafficVehicleComponent.self).first(where: { !$0.1.isActive }) {
            activate(entity: reusable.0, world: world, player: player)
            return
        }

        let entity = world.createEntity()
        let isTruck = Float.random(in: 0...1) < 0.22
        world.add(RenderComponent(assetName: isTruck ? "traffic_truck" : "traffic_car", kind: .car(color: UIColor(
            hue: CGFloat(Float.random(in: 0...1)),
            saturation: 0.55,
            brightness: 0.85,
            alpha: 1
        ))), to: entity)
        world.add(CollisionBoundsComponent(halfExtents: isTruck ? SIMD3<Float>(1.12, 1.05, 3.0) : SIMD3<Float>(0.95, 0.75, 2.1), category: .traffic), to: entity)
        activate(entity: entity, world: world, player: player)
    }

    private func activate(entity: Entity, world: World, player: MovementComponent) {
        let lane = Int.random(in: 0..<laneSystem.laneCount)
        world.add(TrafficVehicleComponent(
            lane: lane,
            speed: Float.random(in: 18...38),
            targetLane: lane,
            laneChangeProgress: 1,
            isActive: true
        ), to: entity)
        world.add(MovementComponent(
            position: SIMD3<Float>(
                laneSystem.xPosition(forLane: lane),
                0,
                player.position.z + Float.random(in: 130...320)
            ),
            velocity: .zero,
            forwardSpeed: 0,
            lateralVelocity: 0,
            yaw: 0,
            lean: 0
        ), to: entity)
    }
}

final class CollisionSystem: GameSystem {
    private let eventBus: EventBus
    private var cooldowns: [CollisionPair: Float] = [:]

    init(eventBus: EventBus) {
        self.eventBus = eventBus
    }

    func update(world: World, time: GameTime) {
        for key in Array(cooldowns.keys) {
            cooldowns[key] = max(0, (cooldowns[key] ?? 0) - time.deltaTime)
        }

        let colliders = world.entitiesWith(CollisionBoundsComponent.self)
        for i in 0..<colliders.count {
            for j in (i + 1)..<colliders.count {
                let a = colliders[i]
                let b = colliders[j]
                guard let moveA = world.component(of: MovementComponent.self, for: a.0),
                      let moveB = world.component(of: MovementComponent.self, for: b.0)
                else { continue }

                if abs(moveA.position.z - moveB.position.z) > 8 { continue }
                if overlaps(posA: moveA.position, extA: a.1.halfExtents, posB: moveB.position, extB: b.1.halfExtents) {
                    let pair = CollisionPair(a.0, b.0)
                    guard (cooldowns[pair] ?? 0) <= 0 else { continue }
                    cooldowns[pair] = 0.22

                    let impulse = max(12, abs(moveA.forwardSpeed - moveB.forwardSpeed))
                    eventBus.publish(.collision(a: a.0, b: b.0, impulse: impulse))
                }
            }
        }
    }

    private func overlaps(posA: SIMD3<Float>, extA: SIMD3<Float>, posB: SIMD3<Float>, extB: SIMD3<Float>) -> Bool {
        abs(posA.x - posB.x) <= extA.x + extB.x &&
        abs(posA.y - posB.y) <= extA.y + extB.y &&
        abs(posA.z - posB.z) <= extA.z + extB.z
    }
}

private struct CollisionPair: Hashable {
    let first: Entity
    let second: Entity

    init(_ a: Entity, _ b: Entity) {
        if a.id.uuidString < b.id.uuidString {
            first = a
            second = b
        } else {
            first = b
            second = a
        }
    }
}
