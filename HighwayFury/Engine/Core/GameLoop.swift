import SceneKit

final class GameLoop: NSObject, SCNSceneRendererDelegate {
    private let world: World
    private let systems: [GameSystem]
    private var lastTime: TimeInterval = 0
    private var elapsed: Float = 0

    init(world: World, systems: [GameSystem]) {
        self.world = world
        self.systems = systems
    }

    func renderer(_ renderer: any SCNSceneRenderer, updateAtTime time: TimeInterval) {
        if lastTime == 0 {
            lastTime = time
            return
        }

        let delta = min(Float(time - lastTime), 1.0 / 30.0)
        lastTime = time
        elapsed += delta

        let gameTime = GameTime(deltaTime: delta, elapsedTime: elapsed)
        for system in systems {
            system.update(world: world, time: gameTime)
        }
    }
}
