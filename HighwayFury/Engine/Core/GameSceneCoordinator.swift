import SceneKit
import UIKit

final class GameSceneCoordinator {
    let world = World()
    let eventBus = EventBus()
    let renderer = SceneKitRenderer()

    private let hud: HUDState
    private let inputProvider: () -> PlayerInput
    private let haptics = HapticsService()
    private let weather = WeatherSystem()

    private var gameLoop: GameLoop?
    private var cameraRig: CameraRig?
    private let laneSystem = LaneSystem(laneCount: 4, laneWidth: 3.6)

    init(hud: HUDState, inputProvider: @escaping () -> PlayerInput) {
        self.hud = hud
        self.inputProvider = inputProvider
    }

    func configure(sceneView: SCNView) {
        guard gameLoop == nil else { return }

        renderer.createScene()
        let road = RoadSystem()
        road.bootstrap(world: world)

        let camera = CameraRig(scene: renderer.scene)
        cameraRig = camera
        sceneView.pointOfView = camera.cameraNode

        createPlayer()
        wireEvents()

        let systems: [GameSystem] = [
            weather,
            PlayerBikeController(inputProvider: inputProvider, weather: weather),
            road,
            EnvironmentPropSystem(),
            TrafficVehicleSystem(laneSystem: laneSystem),
            EnemySpawnSystem(laneSystem: laneSystem),
            EnemyBikerAISystem(laneSystem: laneSystem),
            PoliceDirectorSystem(laneSystem: laneSystem),
            CombatSystem(eventBus: eventBus, inputProvider: inputProvider),
            CollisionSystem(eventBus: eventBus),
            HUDSyncSystem(eventBus: eventBus),
            RenderSyncSystem(renderer: renderer),
            camera
        ]

        let loop = GameLoop(world: world, systems: systems)
        gameLoop = loop

        sceneView.scene = renderer.scene
        sceneView.delegate = loop
        sceneView.preferredFramesPerSecond = 60
        sceneView.antialiasingMode = .multisampling2X
        sceneView.rendersContinuously = true
        sceneView.isPlaying = true
        sceneView.backgroundColor = .black

        haptics.prepare()
    }

    private func createPlayer() {
        let player = world.createEntity()
        world.add(PlayerTagComponent(), to: player)
        world.add(MovementComponent(
            position: SIMD3<Float>(0, 0, 0),
            velocity: .zero,
            forwardSpeed: 18,
            lateralVelocity: 0,
            yaw: 0,
            lean: 0
        ), to: player)
        world.add(BoostComponent(), to: player)
        world.add(CombatComponent(health: 100, maxHealth: 100, currentWeapon: .chain, attackCooldown: 0, invulnerabilityTimer: 0, isKnockedDown: false), to: player)
        world.add(WantedComponent(aggression: 0.15, level: 0, timeSinceLastOffense: 0), to: player)
        world.add(CollisionBoundsComponent(halfExtents: SIMD3<Float>(0.45, 0.9, 1.0), category: .player), to: player)
        world.add(RenderComponent(assetName: "honda_nr", kind: .bike(color: .systemRed)), to: player)
    }

    private func wireEvents() {
        eventBus.subscribe { [weak self] event in
            switch event {
            case .collision(let a, let b, let impulse):
                self?.handleCollision(a: a, b: b, impulse: impulse)
            case .damageApplied:
                self?.haptics.attackConnected()
            case .playerStats(let speed, let health, let boost, let weapon, let wanted):
                Task { @MainActor [weak self] in
                    self?.hud.speedKPH = speed
                    self?.hud.health = health
                    self?.hud.boost = boost
                    self?.hud.weaponName = weapon
                    self?.hud.wantedLevel = wanted
                }
            default:
                break
            }
        }
    }

    private func handleCollision(a: Entity, b: Entity, impulse: Float) {
        cameraRig?.shake(intensity: min(impulse / 95, 0.45), duration: 0.18)
        haptics.collision(intensity: impulse / 80)

        for entity in [a, b] {
            if world.component(of: PlayerTagComponent.self, for: entity) != nil {
                world.update(MovementComponent.self, for: entity) { movement in
                    movement.forwardSpeed *= 0.78
                    movement.lateralVelocity *= -0.38
                }
                world.update(CombatComponent.self, for: entity) { combat in
                    guard combat.invulnerabilityTimer <= 0 else { return }
                    combat.health = max(0, combat.health - impulse * 0.16)
                    combat.invulnerabilityTimer = 0.45
                }
                world.update(WantedComponent.self, for: entity) { wanted in
                    wanted.aggression = min(1, wanted.aggression + 0.08)
                    wanted.timeSinceLastOffense = 0
                }
            }
        }
    }
}
