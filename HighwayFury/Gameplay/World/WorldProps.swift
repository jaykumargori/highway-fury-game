import UIKit

struct EnvironmentPropComponent: Component {
    var kind: EnvironmentPropKind
    var side: Float
    var zOffset: Float
}

enum EnvironmentPropKind {
    case tree
    case sign
    case building
    case light
}

final class EnvironmentPropSystem: GameSystem {
    private let propCount = 58
    private var bootstrapped = false

    func update(world: World, time: GameTime) {
        if !bootstrapped {
            bootstrap(world: world)
            bootstrapped = true
        }

        guard let player = world.entitiesWith(PlayerTagComponent.self).first?.0,
              let playerMove = world.component(of: MovementComponent.self, for: player)
        else { return }

        for (entity, prop) in world.entitiesWith(EnvironmentPropComponent.self) {
            world.update(MovementComponent.self, for: entity) { movement in
                if movement.position.z < playerMove.position.z - 65 {
                    movement.position.z = playerMove.position.z + Float.random(in: 120...430)
                    movement.position.x = prop.side * Float.random(in: 12...30)
                    movement.yaw = prop.side > 0 ? -Float.pi / 2 : Float.pi / 2
                }
            }
        }
    }

    private func bootstrap(world: World) {
        for index in 0..<propCount {
            let entity = world.createEntity()
            let kind = chooseKind(index: index)
            let side: Float = index % 2 == 0 ? -1 : 1
            let z = Float(index) * 18 + Float.random(in: 20...90)
            let color = buildingColor(index: index)

            world.add(EnvironmentPropComponent(kind: kind, side: side, zOffset: z), to: entity)
            world.add(MovementComponent(
                position: SIMD3<Float>(
                    side * Float.random(in: 12...30),
                    0,
                    z
                ),
                velocity: .zero,
                forwardSpeed: 0,
                lateralVelocity: 0,
                yaw: side > 0 ? -Float.pi / 2 : Float.pi / 2,
                lean: 0
            ), to: entity)

            world.add(RenderComponent(
                assetName: assetName(for: kind),
                kind: .prop(color: color)
            ), to: entity)
        }
    }

    private func chooseKind(index: Int) -> EnvironmentPropKind {
        if index % 9 == 0 { return .sign }
        if index % 7 == 0 { return .light }
        if index % 5 == 0 { return .building }
        return .tree
    }

    private func assetName(for kind: EnvironmentPropKind) -> String {
        switch kind {
        case .tree:
            return "roadside_tree"
        case .sign:
            return "roadside_sign"
        case .building:
            return "roadside_building"
        case .light:
            return "roadside_light"
        }
    }

    private func buildingColor(index: Int) -> UIColor {
        let palette: [UIColor] = [
            UIColor(red: 0.54, green: 0.58, blue: 0.62, alpha: 1),
            UIColor(red: 0.43, green: 0.50, blue: 0.56, alpha: 1),
            UIColor(red: 0.62, green: 0.56, blue: 0.49, alpha: 1),
            UIColor(red: 0.38, green: 0.48, blue: 0.43, alpha: 1)
        ]
        return palette[index % palette.count]
    }
}
