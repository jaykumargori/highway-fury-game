import UIKit
import simd

enum AIState {
    case idle
    case chase
    case attack
    case fall
}

struct AIComponent: Component {
    var state: AIState
    var aggression: Float
    var reactionTimer: Float
    var preferredLane: Int
}

struct PoliceComponent: Component {
    var tactic: PoliceTactic
}

enum PoliceTactic {
    case chase
    case ram
    case block
}

struct WantedComponent: Component {
    var aggression: Float
    var level: Int
    var timeSinceLastOffense: Float
}

final class EnemyBikerAISystem: GameSystem {
    private let laneSystem: LaneSystem

    init(laneSystem: LaneSystem) {
        self.laneSystem = laneSystem
    }

    func update(world: World, time: GameTime) {
        guard let player = world.entitiesWith(PlayerTagComponent.self).first?.0,
              let playerMove = world.component(of: MovementComponent.self, for: player)
        else { return }

        for (entity, aiComponent) in world.entitiesWith(AIComponent.self) {
            guard var movement = world.component(of: MovementComponent.self, for: entity),
                  let combat = world.component(of: CombatComponent.self, for: entity)
            else { continue }

            var ai = aiComponent
            let distance = simd_distance(playerMove.position, movement.position)

            if combat.isKnockedDown {
                ai.state = .fall
            }

            switch ai.state {
            case .idle:
                if distance < 95 { ai.state = .chase }

            case .chase:
                let targetX = playerMove.position.x + Float(ai.preferredLane - 1) * 1.4
                let steering = clamp((targetX - movement.position.x) * 0.075, -1, 1)
                movement.position.x += steering * 8.5 * time.deltaTime
                movement.forwardSpeed = lerp(movement.forwardSpeed, playerMove.forwardSpeed * (1.0 + ai.aggression * 0.08), time.deltaTime * 1.7)
                movement.position.z += movement.forwardSpeed * time.deltaTime
                movement.lean = lerp(movement.lean, -steering * 0.36, time.deltaTime * 6)
                if distance < combat.currentWeapon.range + 0.65 { ai.state = .attack }

            case .attack:
                movement.position.z += movement.forwardSpeed * time.deltaTime
                if distance > combat.currentWeapon.range + 1.8 { ai.state = .chase }

            case .fall:
                movement.forwardSpeed *= 0.965
                movement.position.z += movement.forwardSpeed * time.deltaTime
                movement.lean = lerp(movement.lean, 1.2, time.deltaTime * 2)
            }

            world.add(ai, to: entity)
            world.add(movement, to: entity)
        }
    }
}

final class EnemySpawnSystem: GameSystem {
    private let laneSystem: LaneSystem
    private var timer: Float = 1.5

    init(laneSystem: LaneSystem) {
        self.laneSystem = laneSystem
    }

    func update(world: World, time: GameTime) {
        timer -= time.deltaTime
        guard timer <= 0 else { return }
        timer = Float.random(in: 6...10)

        guard let player = world.entitiesWith(PlayerTagComponent.self).first?.0,
              let playerMove = world.component(of: MovementComponent.self, for: player),
              world.entitiesWith(AIComponent.self).count < 5
        else { return }

        let lane = Int.random(in: 0..<laneSystem.laneCount)
        let entity = world.createEntity()
        world.add(AIComponent(state: .idle, aggression: Float.random(in: 0.5...1), reactionTimer: 0, preferredLane: Int.random(in: 0...2)), to: entity)
        world.add(CombatComponent(health: 45, maxHealth: 45, currentWeapon: .kick, attackCooldown: 0, invulnerabilityTimer: 0, isKnockedDown: false), to: entity)
        world.add(CollisionBoundsComponent(halfExtents: SIMD3<Float>(0.45, 0.9, 1.0), category: .enemyBike), to: entity)
        world.add(MovementComponent(
            position: SIMD3<Float>(laneSystem.xPosition(forLane: lane), 0, playerMove.position.z + Float.random(in: 45...95)),
            velocity: .zero,
            forwardSpeed: playerMove.forwardSpeed * Float.random(in: 0.86...1.04),
            lateralVelocity: 0,
            yaw: 0,
            lean: 0
        ), to: entity)
        world.add(RenderComponent(assetName: "enemy_bike", kind: .bike(color: .systemOrange)), to: entity)
    }
}

final class PoliceDirectorSystem: GameSystem {
    private let laneSystem: LaneSystem
    private var spawnTimer: Float = 4

    init(laneSystem: LaneSystem) {
        self.laneSystem = laneSystem
    }

    func update(world: World, time: GameTime) {
        guard let player = world.entitiesWith(PlayerTagComponent.self).first?.0,
              let playerMove = world.component(of: MovementComponent.self, for: player)
        else { return }

        world.update(WantedComponent.self, for: player) { wanted in
            wanted.timeSinceLastOffense += time.deltaTime
            wanted.aggression = min(1, wanted.aggression + time.deltaTime * 0.006)
            if wanted.timeSinceLastOffense > 8 {
                wanted.aggression = max(0, wanted.aggression - time.deltaTime * 0.018)
            }
            wanted.level = Int(wanted.aggression * 5)
        }

        guard let wanted = world.component(of: WantedComponent.self, for: player), wanted.level > 0 else { return }

        spawnTimer -= time.deltaTime
        if spawnTimer <= 0, world.entitiesWith(PoliceComponent.self).count < wanted.level {
            spawnPolice(world: world, player: playerMove, wantedLevel: wanted.level)
            spawnTimer = max(4, 13 - Float(wanted.level) * 1.4)
        }
    }

    private func spawnPolice(world: World, player: MovementComponent, wantedLevel: Int) {
        let lane = Int.random(in: 0..<laneSystem.laneCount)
        let entity = world.createEntity()
        let tactic: PoliceTactic = wantedLevel >= 3 ? .block : .chase
        world.add(PoliceComponent(tactic: tactic), to: entity)
        world.add(AIComponent(state: .chase, aggression: 0.8, reactionTimer: 0, preferredLane: 1), to: entity)
        world.add(CombatComponent(health: 60, maxHealth: 60, currentWeapon: .baton, attackCooldown: 0, invulnerabilityTimer: 0, isKnockedDown: false), to: entity)
        world.add(CollisionBoundsComponent(halfExtents: SIMD3<Float>(0.5, 0.9, 1.05), category: .police), to: entity)
        world.add(MovementComponent(
            position: SIMD3<Float>(laneSystem.xPosition(forLane: lane), 0, player.position.z - 55),
            velocity: .zero,
            forwardSpeed: player.forwardSpeed * 1.12,
            lateralVelocity: 0,
            yaw: 0,
            lean: 0
        ), to: entity)
        world.add(RenderComponent(assetName: "police_bike", kind: .bike(color: .systemBlue)), to: entity)
    }
}
