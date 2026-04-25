import SceneKit
import UIKit

protocol RenderBackend {
    func createScene()
    func attach(entity: Entity, assetName: String, kind: RenderKind)
    func setTransform(entity: Entity, position: SIMD3<Float>, yaw: Float, roll: Float)
    func remove(entity: Entity)
}

enum RenderKind {
    case bike(color: UIColor)
    case car(color: UIColor)
    case road
    case prop(color: UIColor)
}

struct RenderComponent: Component {
    let assetName: String
    let kind: RenderKind
}

final class SceneKitRenderer: RenderBackend {
    let scene = SCNScene()
    private var nodes: [Entity: SCNNode] = [:]
    private let assetRoot = "GameAssets.scnassets"
    private let externalOverrideAssets: Set<String> = ["honda_nr", "road_hd"]
    private var warnedFallbackAssets: Set<String> = []
    private var reportedAssetStatus: Set<String> = []

    func createScene() {
        scene.background.contents = UIColor(red: 0.54, green: 0.70, blue: 0.94, alpha: 1)
        scene.fogStartDistance = 150
        scene.fogEndDistance = 520
        scene.fogColor = UIColor(red: 0.58, green: 0.68, blue: 0.78, alpha: 1)
        addLighting()
        addDistantWorld()
    }

    func attach(entity: Entity, assetName: String, kind: RenderKind) {
        guard nodes[entity] == nil else { return }
        let externalNode = loadExternalAsset(named: assetName)
        let node = externalNode ?? makeNode(assetName: assetName, kind: kind)
        node.name = assetName
        nodes[entity] = node
        scene.rootNode.addChildNode(node)
        reportAssetStatusIfNeeded(assetName: assetName, loadedExternal: externalNode != nil)
    }

    func setTransform(entity: Entity, position: SIMD3<Float>, yaw: Float, roll: Float) {
        guard let node = nodes[entity] else { return }
        node.simdPosition = position
        node.simdEulerAngles = SIMD3<Float>(0, yaw, roll)
    }

    func remove(entity: Entity) {
        nodes[entity]?.removeFromParentNode()
        nodes[entity] = nil
    }

    private func addLighting() {
        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 1200
        sun.light?.castsShadow = true
        sun.light?.shadowMode = .deferred
        sun.eulerAngles = SCNVector3(-Float.pi / 3.0, Float.pi / 4.0, 0)
        scene.rootNode.addChildNode(sun)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 280
        ambient.light?.color = UIColor(white: 0.72, alpha: 1)
        scene.rootNode.addChildNode(ambient)
    }

    private func loadExternalAsset(named assetName: String) -> SCNNode? {
        let candidates: [(name: String, ext: String, subdirectory: String?)] = [
            ("scene", "scn", "\(assetRoot)/\(assetName)"),
            ("scene", "usdz", "\(assetRoot)/\(assetName)"),
            ("scene", "dae", "\(assetRoot)/\(assetName)"),
            (assetName, "scn", assetRoot),
            (assetName, "usdz", assetRoot),
            (assetName, "dae", assetRoot)
        ]

        for candidate in candidates {
            guard let url = Bundle.main.url(forResource: candidate.name, withExtension: candidate.ext, subdirectory: candidate.subdirectory),
                  let assetScene = try? SCNScene(url: url, options: [.convertToYUp: true])
            else { continue }

            let container = SCNNode()
            for child in assetScene.rootNode.childNodes {
                container.addChildNode(child.clone())
            }
            normalizeImportedAsset(container, named: assetName)
            return container
        }

        guard externalOverrideAssets.contains(assetName) else {
            return nil
        }

        if !warnedFallbackAssets.contains(assetName) {
            warnedFallbackAssets.insert(assetName)
            if hasRawOnlyAsset(named: assetName) {
                print("HighwayFury asset warning: \(assetName) is present as raw source but SceneKit runtime needs scene.scn, scene.usdz, or scene.dae.")
            } else {
                print("HighwayFury asset warning: \(assetName) is missing from \(assetRoot). Using built-in fallback model.")
            }
        }

        return nil
    }

    private func normalizeImportedAsset(_ node: SCNNode, named assetName: String) {
        let bounds = node.boundingBox
        let minVec = bounds.min
        let maxVec = bounds.max
        let size = SIMD3<Float>(
            maxVec.x - minVec.x,
            maxVec.y - minVec.y,
            maxVec.z - minVec.z
        )

        guard size.x > 0.001, size.y > 0.001, size.z > 0.001 else { return }

        let center = SIMD3<Float>(
            (minVec.x + maxVec.x) * 0.5,
            (minVec.y + maxVec.y) * 0.5,
            (minVec.z + maxVec.z) * 0.5
        )

        let targetLength: Float
        let sourceLength: Float
        let targetYOffset: Float

        if assetName == "road_hd" {
            targetLength = 84
            sourceLength = size.z
            targetYOffset = -minVec.y
        } else if assetName == "honda_nr" {
            targetLength = 2.2
            sourceLength = max(size.x, size.z)
            targetYOffset = -minVec.y
        } else {
            targetLength = max(size.z, 1)
            sourceLength = size.z
            targetYOffset = -minVec.y
        }

        let scale = targetLength / max(sourceLength, 0.001)
        node.scale = SCNVector3(scale, scale, scale)

        for child in node.childNodes {
            child.position.x -= center.x
            child.position.z -= center.z
            child.position.y += targetYOffset
        }

        if assetName == "road_hd" {
            node.eulerAngles.y = 0
        }
    }

    private func makeNode(assetName: String, kind: RenderKind) -> SCNNode {
        switch kind {
        case .bike(let color):
            if assetName.contains("police") {
                return makePoliceBike()
            }
            if assetName.contains("enemy") {
                return makeCombatBike(color: color, accent: .black)
            }
            return makeCombatBike(color: color, accent: UIColor(red: 0.10, green: 0.12, blue: 0.13, alpha: 1), useHondaTextures: assetName == "honda_nr")
        case .car(let color):
            if assetName.contains("truck") {
                return makeTruck(color: color)
            }
            return makeTrafficCar(color: color)
        case .road:
            return makeRoad(useRoadHDTexture: assetName == "road_hd")
        case .prop(let color):
            return makeProp(assetName: assetName, color: color)
        }
    }

    private func makeCombatBike(color: UIColor, accent: UIColor, useHondaTextures: Bool = false) -> SCNNode {
        let root = SCNNode()

        let body = SCNBox(width: 0.58, height: 0.38, length: 1.85, chamferRadius: 0.10)
        body.firstMaterial?.diffuse.contents = useHondaTextures ? bundledImage("honda_nr/textures/75_$albedo.png") ?? color : color
        let bodyNode = SCNNode(geometry: body)
        bodyNode.position.y = 0.58
        root.addChildNode(bodyNode)

        let tank = SCNBox(width: 0.48, height: 0.26, length: 0.74, chamferRadius: 0.12)
        tank.firstMaterial?.diffuse.contents = useHondaTextures ? bundledImage("honda_nr/textures/75_$albedo_1.jpg") ?? color : color.withAlphaComponent(0.95)
        let tankNode = SCNNode(geometry: tank)
        tankNode.position = SCNVector3(0, 0.88, -0.18)
        tankNode.eulerAngles.x = -0.20
        root.addChildNode(tankNode)

        let seat = SCNBox(width: 0.44, height: 0.16, length: 0.78, chamferRadius: 0.08)
        seat.firstMaterial?.diffuse.contents = accent
        let seatNode = SCNNode(geometry: seat)
        seatNode.position = SCNVector3(0, 0.88, 0.34)
        root.addChildNode(seatNode)

        let fork = SCNCylinder(radius: 0.035, height: 0.82)
        fork.firstMaterial?.diffuse.contents = UIColor(white: 0.72, alpha: 1)
        for x in [-0.18, 0.18] {
            let forkNode = SCNNode(geometry: fork.copy() as? SCNGeometry)
            forkNode.position = SCNVector3(Float(x), 0.63, 0.84)
            forkNode.eulerAngles.x = 0.28
            root.addChildNode(forkNode)
        }

        let handle = SCNBox(width: 0.82, height: 0.05, length: 0.08, chamferRadius: 0.03)
        handle.firstMaterial?.diffuse.contents = UIColor(white: 0.05, alpha: 1)
        let handleNode = SCNNode(geometry: handle)
        handleNode.position = SCNVector3(0, 1.08, 0.86)
        root.addChildNode(handleNode)

        let rider = SCNCapsule(capRadius: 0.22, height: 0.78)
        rider.firstMaterial?.diffuse.contents = UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1)
        let riderNode = SCNNode(geometry: rider)
        riderNode.position = SCNVector3(0, 1.16, 0.08)
        riderNode.eulerAngles.x = Float.pi / 2.35
        root.addChildNode(riderNode)

        let helmet = SCNSphere(radius: 0.20)
        helmet.segmentCount = 12
        helmet.firstMaterial?.diffuse.contents = useHondaTextures ? UIColor(red: 0.86, green: 0.08, blue: 0.07, alpha: 1) : color
        let helmetNode = SCNNode(geometry: helmet)
        helmetNode.position = SCNVector3(0, 1.48, 0.42)
        root.addChildNode(helmetNode)

        let exhaust = SCNCylinder(radius: 0.045, height: 0.82)
        exhaust.firstMaterial?.diffuse.contents = UIColor(white: 0.38, alpha: 1)
        let exhaustNode = SCNNode(geometry: exhaust)
        exhaustNode.position = SCNVector3(-0.36, 0.51, -0.16)
        exhaustNode.eulerAngles.x = Float.pi / 2.0
        root.addChildNode(exhaustNode)

        for z in [-0.72, 0.72] {
            let wheel = SCNTorus(ringRadius: 0.26, pipeRadius: 0.06)
            wheel.firstMaterial?.diffuse.contents = UIColor.black
            let wheelNode = SCNNode(geometry: wheel)
            wheelNode.position = SCNVector3(0, 0.28, Float(z))
            wheelNode.eulerAngles.y = Float.pi / 2.0
            root.addChildNode(wheelNode)

            let hub = SCNCylinder(radius: 0.12, height: 0.14)
            hub.firstMaterial?.diffuse.contents = UIColor(white: 0.78, alpha: 1)
            let hubNode = SCNNode(geometry: hub)
            hubNode.position = SCNVector3(0, 0.28, Float(z))
            hubNode.eulerAngles.z = Float.pi / 2.0
            root.addChildNode(hubNode)
        }

        return root
    }

    private func makePoliceBike() -> SCNNode {
        let root = makeCombatBike(color: .systemBlue, accent: .white)

        let beacon = SCNBox(width: 0.42, height: 0.10, length: 0.16, chamferRadius: 0.04)
        let red = material(.systemRed)
        let blue = material(.systemBlue)
        beacon.materials = [red, blue, red, blue, red, blue]
        let beaconNode = SCNNode(geometry: beacon)
        beaconNode.position = SCNVector3(0, 1.04, -0.46)
        root.addChildNode(beaconNode)

        let shield = SCNBox(width: 0.68, height: 0.34, length: 0.04, chamferRadius: 0.05)
        shield.firstMaterial?.diffuse.contents = UIColor.white.withAlphaComponent(0.78)
        let shieldNode = SCNNode(geometry: shield)
        shieldNode.position = SCNVector3(0, 1.03, 1.02)
        root.addChildNode(shieldNode)
        return root
    }

    private func makeTrafficCar(color: UIColor) -> SCNNode {
        let root = SCNNode()

        let body = SCNBox(width: 1.88, height: 0.72, length: 4.3, chamferRadius: 0.16)
        body.firstMaterial?.diffuse.contents = color
        let bodyNode = SCNNode(geometry: body)
        bodyNode.position.y = 0.62
        root.addChildNode(bodyNode)

        let cabin = SCNBox(width: 1.42, height: 0.68, length: 1.72, chamferRadius: 0.12)
        cabin.firstMaterial?.diffuse.contents = UIColor(red: 0.18, green: 0.28, blue: 0.35, alpha: 1)
        let cabinNode = SCNNode(geometry: cabin)
        cabinNode.position = SCNVector3(0, 1.18, -0.28)
        root.addChildNode(cabinNode)

        let windshield = SCNBox(width: 1.22, height: 0.42, length: 0.04, chamferRadius: 0.03)
        windshield.firstMaterial?.diffuse.contents = UIColor(red: 0.55, green: 0.78, blue: 0.92, alpha: 0.85)
        let glass = SCNNode(geometry: windshield)
        glass.position = SCNVector3(0, 1.26, 0.61)
        root.addChildNode(glass)

        addWheelSet(to: root, x: 0.88, zFront: 1.38, zBack: -1.38, radius: 0.30)
        addLights(to: root, frontZ: 2.18, backZ: -2.18)

        return root
    }

    private func makeTruck(color: UIColor) -> SCNNode {
        let root = SCNNode()

        let cab = SCNBox(width: 2.15, height: 1.45, length: 2.05, chamferRadius: 0.12)
        cab.firstMaterial?.diffuse.contents = color
        let cabNode = SCNNode(geometry: cab)
        cabNode.position = SCNVector3(0, 0.98, 1.55)
        root.addChildNode(cabNode)

        let box = SCNBox(width: 2.22, height: 1.7, length: 4.15, chamferRadius: 0.08)
        box.firstMaterial?.diffuse.contents = UIColor(red: 0.76, green: 0.78, blue: 0.74, alpha: 1)
        let boxNode = SCNNode(geometry: box)
        boxNode.position = SCNVector3(0, 1.08, -1.55)
        root.addChildNode(boxNode)

        addWheelSet(to: root, x: 1.06, zFront: 1.85, zBack: -2.65, radius: 0.36)
        addLights(to: root, frontZ: 2.65, backZ: -3.66)
        return root
    }

    private func makeRoad(useRoadHDTexture: Bool = false) -> SCNNode {
        let root = SCNNode()
        let road = makeRoadPlaneGeometry(width: 17.2, length: 84)
        let roadMaterial = material(UIColor(red: 0.07, green: 0.075, blue: 0.08, alpha: 1))
        if useRoadHDTexture, let texture = bundledImage("road_hd/textures/Scene_-_Root_baseColor.jpeg") {
            roadMaterial.diffuse.contents = texture
            roadMaterial.diffuse.wrapS = .repeat
            roadMaterial.diffuse.wrapT = .repeat
            roadMaterial.diffuse.mipFilter = .linear
            roadMaterial.diffuse.minificationFilter = .linear
            roadMaterial.diffuse.magnificationFilter = .linear
            roadMaterial.diffuse.contentsTransform = SCNMatrix4MakeScale(2, 28, 1)
        }
        roadMaterial.roughness.contents = 0.92
        road.firstMaterial = roadMaterial
        let roadNode = SCNNode(geometry: road)
        roadNode.position.y = 0.02
        root.addChildNode(roadNode)

        let shoulder = SCNBox(width: 1.2, height: 0.09, length: 84, chamferRadius: 0)
        shoulder.firstMaterial?.diffuse.contents = UIColor(red: 0.45, green: 0.45, blue: 0.40, alpha: 1)
        for x in [-9.2, 9.2] {
            let node = SCNNode(geometry: shoulder.copy() as? SCNGeometry)
            node.position = SCNVector3(Float(x), -0.002, 0)
            root.addChildNode(node)
        }

        let barrier = SCNBox(width: 0.22, height: 0.42, length: 84, chamferRadius: 0.04)
        barrier.firstMaterial?.diffuse.contents = UIColor(red: 0.76, green: 0.77, blue: 0.72, alpha: 1)
        for x in [-8.4, 8.4] {
            let node = SCNNode(geometry: barrier.copy() as? SCNGeometry)
            node.position = SCNVector3(Float(x), 0.24, 0)
            root.addChildNode(node)
        }

        for x in [-5.4, -1.8, 1.8, 5.4] {
            let line = SCNBox(width: 0.08, height: 0.015, length: 4.0, chamferRadius: 0)
            line.firstMaterial?.diffuse.contents = UIColor(white: 0.9, alpha: 1)
            for z in stride(from: -36.0, through: 36.0, by: 12.0) {
                let stripe = SCNNode(geometry: line.copy() as? SCNGeometry)
                stripe.position = SCNVector3(Float(x), 0.06, Float(z))
                root.addChildNode(stripe)
            }
        }

        return root
    }

    private func makeRoadPlaneGeometry(width: Float, length: Float) -> SCNGeometry {
        let halfWidth = width * 0.5
        let halfLength = length * 0.5
        let vertices = [
            SCNVector3(-halfWidth, 0, -halfLength),
            SCNVector3(halfWidth, 0, -halfLength),
            SCNVector3(-halfWidth, 0, halfLength),
            SCNVector3(halfWidth, 0, halfLength)
        ]
        let normals = Array(repeating: SCNVector3(0, 1, 0), count: 4)
        let texcoords = [
            CGPoint(x: 0, y: 0),
            CGPoint(x: 1, y: 0),
            CGPoint(x: 0, y: 1),
            CGPoint(x: 1, y: 1)
        ]
        let indices: [UInt16] = [0, 1, 2, 1, 3, 2]

        return SCNGeometry(
            sources: [
                SCNGeometrySource(vertices: vertices),
                SCNGeometrySource(normals: normals),
                SCNGeometrySource(textureCoordinates: texcoords)
            ],
            elements: [
                SCNGeometryElement(indices: indices, primitiveType: .triangles)
            ]
        )
    }

    private func makeProp(assetName: String, color: UIColor) -> SCNNode {
        if assetName.contains("tree") {
            return makeTree()
        }
        if assetName.contains("sign") {
            return makeRoadSign()
        }
        if assetName.contains("building") {
            return makeBuilding(color: color)
        }
        if assetName.contains("light") {
            return makeStreetLight()
        }

        let geometry = SCNBox(width: 1.0, height: 3.0, length: 1.0, chamferRadius: 0.04)
        geometry.firstMaterial?.diffuse.contents = color
        return SCNNode(geometry: geometry)
    }

    private func makeTree() -> SCNNode {
        let root = SCNNode()
        let trunk = SCNCylinder(radius: 0.16, height: 1.7)
        trunk.firstMaterial?.diffuse.contents = UIColor(red: 0.34, green: 0.20, blue: 0.11, alpha: 1)
        let trunkNode = SCNNode(geometry: trunk)
        trunkNode.position.y = 0.85
        root.addChildNode(trunkNode)

        let crown = SCNCone(topRadius: 0, bottomRadius: 0.92, height: 2.1)
        crown.radialSegmentCount = 7
        crown.firstMaterial?.diffuse.contents = UIColor(red: 0.08, green: 0.38, blue: 0.20, alpha: 1)
        let crownNode = SCNNode(geometry: crown)
        crownNode.position.y = 2.35
        root.addChildNode(crownNode)
        return root
    }

    private func makeRoadSign() -> SCNNode {
        let root = SCNNode()
        let post = SCNCylinder(radius: 0.045, height: 1.8)
        post.firstMaterial?.diffuse.contents = UIColor(white: 0.7, alpha: 1)
        let postNode = SCNNode(geometry: post)
        postNode.position.y = 0.9
        root.addChildNode(postNode)

        let panel = SCNBox(width: 1.2, height: 0.55, length: 0.06, chamferRadius: 0.04)
        panel.firstMaterial?.diffuse.contents = UIColor(red: 0.95, green: 0.78, blue: 0.18, alpha: 1)
        let panelNode = SCNNode(geometry: panel)
        panelNode.position = SCNVector3(0, 1.72, 0)
        root.addChildNode(panelNode)
        return root
    }

    private func makeBuilding(color: UIColor) -> SCNNode {
        let root = SCNNode()
        let height = CGFloat.random(in: 3.6...8.5)
        let depth = CGFloat.random(in: 2.4...5.4)
        let body = SCNBox(width: CGFloat.random(in: 2.4...4.8), height: height, length: depth, chamferRadius: 0.08)
        body.firstMaterial?.diffuse.contents = color
        let bodyNode = SCNNode(geometry: body)
        bodyNode.position.y = Float(height) * 0.5
        root.addChildNode(bodyNode)

        let window = SCNBox(width: 0.32, height: 0.36, length: 0.035, chamferRadius: 0.02)
        window.firstMaterial?.diffuse.contents = UIColor(red: 0.90, green: 0.78, blue: 0.42, alpha: 1)
        for y in stride(from: 1.2, to: Double(height) - 0.4, by: 0.9) {
            for x in stride(from: -0.9, through: 0.9, by: 0.9) {
                let node = SCNNode(geometry: window.copy() as? SCNGeometry)
                node.position = SCNVector3(Float(x), Float(y), Float(depth / 2.0 + 0.025))
                root.addChildNode(node)
            }
        }
        return root
    }

    private func makeStreetLight() -> SCNNode {
        let root = SCNNode()
        let pole = SCNCylinder(radius: 0.045, height: 4.2)
        pole.firstMaterial?.diffuse.contents = UIColor(white: 0.58, alpha: 1)
        let poleNode = SCNNode(geometry: pole)
        poleNode.position.y = 2.1
        root.addChildNode(poleNode)

        let arm = SCNBox(width: 1.2, height: 0.06, length: 0.06, chamferRadius: 0.03)
        arm.firstMaterial?.diffuse.contents = UIColor(white: 0.58, alpha: 1)
        let armNode = SCNNode(geometry: arm)
        armNode.position = SCNVector3(-0.55, 4.08, 0)
        root.addChildNode(armNode)

        let lamp = SCNSphere(radius: 0.16)
        lamp.firstMaterial?.diffuse.contents = UIColor(red: 1.0, green: 0.86, blue: 0.42, alpha: 1)
        let lampNode = SCNNode(geometry: lamp)
        lampNode.position = SCNVector3(-1.15, 3.95, 0)
        root.addChildNode(lampNode)
        return root
    }

    private func addWheelSet(to root: SCNNode, x: Float, zFront: Float, zBack: Float, radius: CGFloat) {
        for z in [zFront, zBack] {
            for side in [-x, x] {
                let wheel = SCNTorus(ringRadius: radius, pipeRadius: radius * 0.25)
                wheel.firstMaterial?.diffuse.contents = UIColor.black
                let wheelNode = SCNNode(geometry: wheel)
                wheelNode.position = SCNVector3(side, Float(radius), z)
                wheelNode.eulerAngles.y = Float.pi / 2.0
                root.addChildNode(wheelNode)

                let hub = SCNCylinder(radius: radius * 0.42, height: 0.11)
                hub.firstMaterial?.diffuse.contents = UIColor(white: 0.78, alpha: 1)
                let hubNode = SCNNode(geometry: hub)
                hubNode.position = wheelNode.position
                hubNode.eulerAngles.z = Float.pi / 2.0
                root.addChildNode(hubNode)
            }
        }
    }

    private func addLights(to root: SCNNode, frontZ: Float, backZ: Float) {
        let head = SCNBox(width: 0.34, height: 0.16, length: 0.05, chamferRadius: 0.03)
        head.firstMaterial?.diffuse.contents = UIColor(red: 1.0, green: 0.94, blue: 0.62, alpha: 1)
        for x in [-0.48, 0.48] {
            let node = SCNNode(geometry: head.copy() as? SCNGeometry)
            node.position = SCNVector3(Float(x), 0.72, frontZ)
            root.addChildNode(node)
        }

        let tail = SCNBox(width: 0.28, height: 0.14, length: 0.05, chamferRadius: 0.03)
        tail.firstMaterial?.diffuse.contents = UIColor.systemRed
        for x in [-0.48, 0.48] {
            let node = SCNNode(geometry: tail.copy() as? SCNGeometry)
            node.position = SCNVector3(Float(x), 0.72, backZ)
            root.addChildNode(node)
        }
    }

    private func addDistantWorld() {
        let ground = SCNBox(width: 320, height: 0.08, length: 1400, chamferRadius: 0)
        ground.firstMaterial?.diffuse.contents = UIColor(red: 0.23, green: 0.42, blue: 0.25, alpha: 1)
        ground.firstMaterial?.roughness.contents = 1.0
        let groundNode = SCNNode(geometry: ground)
        groundNode.position = SCNVector3(0, -0.18, 520)
        scene.rootNode.addChildNode(groundNode)

        for index in 0..<18 {
            let mountain = SCNCone(topRadius: 0, bottomRadius: CGFloat.random(in: 18...38), height: CGFloat.random(in: 18...42))
            mountain.radialSegmentCount = 5
            mountain.firstMaterial?.diffuse.contents = UIColor(red: 0.20, green: 0.28, blue: 0.35, alpha: 1)
            let node = SCNNode(geometry: mountain)
            let side: Float = index % 2 == 0 ? -1 : 1
            node.position = SCNVector3(side * Float.random(in: 70...130), 6, Float(index) * 60 + 80)
            scene.rootNode.addChildNode(node)
        }
    }

    private func material(_ color: UIColor) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.roughness.contents = 0.75
        return material
    }

    private func bundledImage(_ relativePath: String) -> UIImage? {
        let nsPath = relativePath as NSString
        let directory = "\(assetRoot)/\(nsPath.deletingLastPathComponent)"
        let filename = nsPath.lastPathComponent as NSString
        let name = filename.deletingPathExtension
        let ext = filename.pathExtension.isEmpty ? nil : filename.pathExtension

        guard let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: directory) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    private func hasRawOnlyAsset(named assetName: String) -> Bool {
        let hasSceneKitAsset = [
            ("scene", "scn", "\(assetRoot)/\(assetName)"),
            ("scene", "usdz", "\(assetRoot)/\(assetName)"),
            ("scene", "dae", "\(assetRoot)/\(assetName)"),
            (assetName, "scn", assetRoot),
            (assetName, "usdz", assetRoot),
            (assetName, "dae", assetRoot)
        ].contains { hasBundledResource(named: $0.0, ext: $0.1, subdirectory: $0.2) }

        guard !hasSceneKitAsset else { return false }

        return [
            ("scene", "gltf", "\(assetRoot)/\(assetName)"),
            ("scene", "glb", "\(assetRoot)/\(assetName)"),
            ("75.FBX", "fbx", "\(assetRoot)/\(assetName)/source")
        ].contains { hasBundledResource(named: $0.0, ext: $0.1, subdirectory: $0.2) }
    }

    private func hasBundledResource(named name: String, ext: String, subdirectory: String?) -> Bool {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: subdirectory) != nil
    }

    private func reportAssetStatusIfNeeded(assetName: String, loadedExternal: Bool) {
        guard externalOverrideAssets.contains(assetName), !reportedAssetStatus.contains(assetName) else { return }
        reportedAssetStatus.insert(assetName)

        if loadedExternal {
            print("HighwayFury asset status: \(assetName) loaded external SceneKit asset.")
        } else if hasRawOnlyAsset(named: assetName) {
            print("HighwayFury asset status: \(assetName) using fallback (raw source detected, convert to .scn/.usdz/.dae).")
        } else {
            print("HighwayFury asset status: \(assetName) using fallback (asset missing from \(assetRoot)).")
        }
    }
}

final class RenderSyncSystem: GameSystem {
    private let renderer: RenderBackend

    init(renderer: RenderBackend) {
        self.renderer = renderer
    }

    func update(world: World, time: GameTime) {
        for (entity, render) in world.entitiesWith(RenderComponent.self) {
            renderer.attach(entity: entity, assetName: render.assetName, kind: render.kind)
            guard let movement = world.component(of: MovementComponent.self, for: entity) else { continue }
            renderer.setTransform(entity: entity, position: movement.position, yaw: movement.yaw, roll: movement.lean)
        }
    }
}
