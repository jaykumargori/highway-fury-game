import simd

enum AttackSide {
    case left
    case right
}

enum WeaponKind: String {
    case punch = "Punch"
    case kick = "Kick"
    case chain = "Chain"
    case baton = "Baton"
}

struct Weapon {
    let kind: WeaponKind
    let damage: Float
    let range: Float
    let cooldown: Float

    static let punch = Weapon(kind: .punch, damage: 12, range: 2.0, cooldown: 0.35)
    static let kick = Weapon(kind: .kick, damage: 18, range: 2.35, cooldown: 0.55)
    static let chain = Weapon(kind: .chain, damage: 28, range: 3.35, cooldown: 0.85)
    static let baton = Weapon(kind: .baton, damage: 22, range: 2.7, cooldown: 0.7)
}

struct CombatComponent: Component {
    var health: Float
    var maxHealth: Float
    var currentWeapon: Weapon
    var attackCooldown: Float
    var invulnerabilityTimer: Float
    var isKnockedDown: Bool
}

final class CombatSystem: GameSystem {
    private let eventBus: EventBus
    private let inputProvider: () -> PlayerInput

    init(eventBus: EventBus, inputProvider: @escaping () -> PlayerInput) {
        self.eventBus = eventBus
        self.inputProvider = inputProvider
    }

    func update(world: World, time: GameTime) {
        for (entity, _) in world.entitiesWith(CombatComponent.self) {
            world.update(CombatComponent.self, for: entity) { combat in
                combat.attackCooldown = max(0, combat.attackCooldown - time.deltaTime)
                combat.invulnerabilityTimer = max(0, combat.invulnerabilityTimer - time.deltaTime)
            }
        }

        handlePlayerAttack(world: world)
    }

    private func handlePlayerAttack(world: World) {
        let input = inputProvider()
        guard input.attackLeft || input.attackRight else { return }
        guard let player = world.entitiesWith(PlayerTagComponent.self).first?.0,
              var combat = world.component(of: CombatComponent.self, for: player),
              let movement = world.component(of: MovementComponent.self, for: player),
              combat.attackCooldown <= 0
        else { return }

        let side: AttackSide = input.attackLeft ? .left : .right
        let targets = findTargets(world: world, attacker: player, movement: movement, side: side, weapon: combat.currentWeapon)

        for target in targets {
            applyDamage(world: world, attacker: player, target: target, amount: combat.currentWeapon.damage)
        }

        combat.attackCooldown = combat.currentWeapon.cooldown
        world.add(combat, to: player)
    }

    private func findTargets(world: World, attacker: Entity, movement: MovementComponent, side: AttackSide, weapon: Weapon) -> [Entity] {
        let forward = SIMD3<Float>(sin(movement.yaw), 0, cos(movement.yaw))
        let right = SIMD3<Float>(cos(movement.yaw), 0, -sin(movement.yaw))
        let sideVector = side == .right ? right : -right

        return world.entitiesWith(CombatComponent.self).compactMap { entity, targetCombat in
            guard entity != attacker, !targetCombat.isKnockedDown,
                  let targetMove = world.component(of: MovementComponent.self, for: entity)
            else { return nil }

            let delta = targetMove.position - movement.position
            let distance = simd_length(delta)
            guard distance <= weapon.range, distance > 0.001 else { return nil }

            let direction = simd_normalize(delta)
            let sideDot = simd_dot(direction, sideVector)
            let forwardDot = simd_dot(direction, forward)
            return sideDot > 0.42 && forwardDot > -0.45 ? entity : nil
        }
    }

    private func applyDamage(world: World, attacker: Entity, target: Entity, amount: Float) {
        guard var combat = world.component(of: CombatComponent.self, for: target),
              combat.invulnerabilityTimer <= 0
        else { return }

        combat.health -= amount
        combat.invulnerabilityTimer = 0.25
        if combat.health <= 0 {
            combat.isKnockedDown = true
            eventBus.publish(.entityKnockedDown(target))
        }
        world.add(combat, to: target)
        eventBus.publish(.damageApplied(attacker: attacker, target: target, amount: amount))
    }
}
