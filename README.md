# Highway Fury

Original iOS motorcycle combat racing prototype built with Swift, SwiftUI, and SceneKit.

## Open

Open `HighwayFury.xcodeproj` in Xcode 16 or newer and run the `HighwayFury` scheme on an iPhone simulator or device.

## Controls

- Drag left/right: steer
- Drag down: brake
- Tap left/right side: attack left/right
- Double tap: boost

## Architecture

- `Engine/ECS`: lightweight entity/component/system model
- `Engine/Rendering`: SceneKit renderer behind a render abstraction
- `Engine/Core`: SceneKit-backed game loop and scene coordinator
- `Gameplay/Player`: arcade motorcycle controller and boost
- `Gameplay/World`: recycling road segments and weather grip modifiers
- `Gameplay/Vehicles`: lane traffic and broad-phase collision
- `Gameplay/Combat`: weapon data, hit arcs, cooldowns, damage
- `Gameplay/AI`: enemy biker and police director systems
- `Gameplay/HUD`: SwiftUI glass HUD and haptic hooks

SceneKit is isolated to rendering and app surface code so gameplay systems can be migrated toward a Metal backend later.

## Assets

The app now loads the provided `honda_nr` bike asset and `road_hd` road asset from `HighwayFury/GameAssets.scnassets`. If a runtime cannot decode a source format, the renderer falls back to native SceneKit low-poly models so the game still runs.

For external open/free assets, use `HighwayFury/GameAssets.scnassets`. The renderer automatically tries to load matching `.scn`, `.usdz`, `.dae`, `.fbx`, or `.gltf` files before using the native fallback models.

Suggested source: RgsDev's Free Low Poly Vehicles Pack on Sketchfab. Check the license on the asset page before shipping.
