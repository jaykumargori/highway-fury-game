import Foundation

struct Entity: Hashable, Identifiable {
    let id = UUID()
}

protocol Component { }

protocol GameSystem {
    func update(world: World, time: GameTime)
}

struct GameTime {
    let deltaTime: Float
    let elapsedTime: Float
}

final class World {
    private var components: [ObjectIdentifier: [Entity: Component]] = [:]
    private(set) var entities: Set<Entity> = []

    func createEntity() -> Entity {
        let entity = Entity()
        entities.insert(entity)
        return entity
    }

    func destroy(_ entity: Entity) {
        entities.remove(entity)
        for key in components.keys {
            components[key]?[entity] = nil
        }
    }

    func add<T: Component>(_ component: T, to entity: Entity) {
        components[ObjectIdentifier(T.self), default: [:]][entity] = component
    }

    func component<T: Component>(of type: T.Type, for entity: Entity) -> T? {
        components[ObjectIdentifier(T.self)]?[entity] as? T
    }

    func update<T: Component>(_ type: T.Type, for entity: Entity, _ mutate: (inout T) -> Void) {
        let key = ObjectIdentifier(T.self)
        guard var value = components[key]?[entity] as? T else { return }
        mutate(&value)
        components[key]?[entity] = value
    }

    func entitiesWith<T: Component>(_ type: T.Type) -> [(Entity, T)] {
        components[ObjectIdentifier(T.self)]?.compactMap { entity, component in
            guard let typed = component as? T else { return nil }
            return (entity, typed)
        } ?? []
    }
}
