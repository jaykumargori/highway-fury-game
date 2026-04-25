# Game Asset Drop Folder

The renderer first looks here for real SceneKit-compatible assets before using the built-in optimized low-poly fallback models.

Supported override names:

- `player_bike.scn`, `player_bike.usdz`, or `player_bike.dae`
- `honda_nr/scene.scn`, `honda_nr/scene.usdz`, or `honda_nr/scene.dae`
- `road_hd/scene.scn`, `road_hd/scene.usdz`, or `road_hd/scene.dae`
- `enemy_bike.scn`, `enemy_bike.usdz`, or `enemy_bike.dae`
- `police_bike.scn`, `police_bike.usdz`, or `police_bike.dae`
- `traffic_car.scn`, `traffic_car.usdz`, or `traffic_car.dae`
- `traffic_truck.scn`, `traffic_truck.usdz`, or `traffic_truck.dae`
- `roadside_tree.scn`, `roadside_sign.scn`, `roadside_building.scn`, `roadside_light.scn`

Recommended free source:

- RgsDev Free Low Poly Vehicles Pack on Sketchfab. The listing describes the vehicle pack and includes police cars, trucks, buses, and other low-poly game-ready vehicles.

Import pipeline:

1. Download assets with a license suitable for your project.
2. Convert to `.scn` or `.usdz` in Xcode or Reality Converter.
3. Keep pivots centered at ground contact.
4. Keep forward direction consistent with positive Z.
5. Use low-poly meshes and compressed textures for mobile.
