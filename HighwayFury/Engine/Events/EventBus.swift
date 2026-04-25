enum GameEvent {
    case damageApplied(attacker: Entity, target: Entity, amount: Float)
    case entityKnockedDown(Entity)
    case collision(a: Entity, b: Entity, impulse: Float)
    case playerStats(speedKPH: Int, health: Float, boost: Float, weapon: String, wanted: Int)
}

final class EventBus {
    typealias Handler = (GameEvent) -> Void
    private var handlers: [Handler] = []

    func subscribe(_ handler: @escaping Handler) {
        handlers.append(handler)
    }

    func publish(_ event: GameEvent) {
        for handler in handlers {
            handler(event)
        }
    }
}
