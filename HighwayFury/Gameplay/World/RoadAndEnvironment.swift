import SceneKit
import UIKit

struct LaneSystem {
    let laneCount: Int
    let laneWidth: Float

    func xPosition(forLane lane: Int) -> Float {
        let center = Float(laneCount - 1) * 0.5
        return (Float(lane) - center) * laneWidth
    }

    func nearestLane(forX x: Float) -> Int {
        let center = Float(laneCount - 1) * 0.5
        return Int(clamp(round(x / laneWidth + center), 0, Float(laneCount - 1)))
    }
}

struct RoadTagComponent: Component {
    var index: Int
}

final class RoadSystem: GameSystem {
    private let segmentLength: Float = 84
    private let segmentCount: Int

    init(segmentCount: Int = 12) {
        self.segmentCount = segmentCount
    }

    func bootstrap(world: World) {
        for index in 0..<segmentCount {
            let entity = world.createEntity()
            world.add(RoadTagComponent(index: index), to: entity)
            world.add(MovementComponent(
                position: SIMD3<Float>(0, -0.05, Float(index) * segmentLength),
                velocity: .zero,
                forwardSpeed: 0,
                lateralVelocity: 0,
                yaw: 0,
                lean: 0
            ), to: entity)
            world.add(RenderComponent(assetName: "road_hd", kind: .road), to: entity)
        }
    }

    func update(world: World, time: GameTime) {
        guard let player = world.entitiesWith(PlayerTagComponent.self).first,
              let playerMove = world.component(of: MovementComponent.self, for: player.0)
        else { return }

        for (entity, road) in world.entitiesWith(RoadTagComponent.self) {
            world.update(MovementComponent.self, for: entity) { movement in
                if movement.position.z < playerMove.position.z - segmentLength * 1.5 {
                    movement.position.z += Float(segmentCount) * segmentLength
                    movement.position.x = sin(Float(road.index) * 0.72 + playerMove.position.z * 0.002) * 1.6
                }
            }
        }
    }
}

enum WeatherState {
    case clear
    case rain(Float)
}

final class WeatherSystem: GameSystem {
    private(set) var state: WeatherState = .clear
    private var timer: Float = 0

    var gripMultiplier: Float {
        switch state {
        case .clear:
            return 1
        case .rain(let intensity):
            return 1 - min(intensity * 0.22, 0.22)
        }
    }

    func update(world: World, time: GameTime) {
        timer += time.deltaTime
        let rainPulse = (sin(timer * 0.045) + 1) * 0.5
        state = rainPulse > 0.73 ? .rain(Float((rainPulse - 0.73) / 0.27)) : .clear
    }
}
