import SwiftUI
import UIKit
import QuartzCore

@MainActor
final class HUDState: ObservableObject {
    @Published var speedKPH: Int = 0
    @Published var health: Float = 1
    @Published var weaponName: String = "Punch"
    @Published var boost: Float = 1
    @Published var wantedLevel: Int = 0
}

struct GameHUDView: View {
    @ObservedObject var hud: HUDState

    var body: some View {
        VStack {
            HStack(alignment: .top) {
                glassPanel {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(hud.speedKPH)")
                            .font(.system(size: 38, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("KM/H")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                glassPanel {
                    VStack(alignment: .trailing, spacing: 8) {
                        Text(hud.weaponName)
                            .font(.headline)
                            .lineLimit(1)
                        ProgressView(value: hud.health)
                            .tint(.red)
                        ProgressView(value: hud.boost)
                            .tint(.cyan)
                    }
                    .frame(width: 150)
                }
            }

            Spacer()

            if hud.wantedLevel > 0 {
                glassPanel {
                    HStack(spacing: 7) {
                        ForEach(0..<5, id: \.self) { index in
                            Circle()
                                .fill(index < hud.wantedLevel ? Color.blue : Color.white.opacity(0.22))
                                .frame(width: 9, height: 9)
                        }
                    }
                }
                .transition(.opacity.combined(with: .scale))
            }
        }
        .animation(.snappy, value: hud.wantedLevel)
    }

    private func glassPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(14)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            }
    }
}

final class HapticsService {
    private let impact = UIImpactFeedbackGenerator(style: .heavy)
    private let light = UIImpactFeedbackGenerator(style: .light)
    private var lastAttackTime: CFTimeInterval = 0
    private var lastCollisionTime: CFTimeInterval = 0
    #if targetEnvironment(simulator)
    private let isEnabled = false
    #else
    private let isEnabled = true
    #endif

    func prepare() {
        guard isEnabled else { return }
        DispatchQueue.main.async { [impact, light] in
            impact.prepare()
            light.prepare()
        }
    }

    func attackConnected() {
        guard isEnabled else { return }
        let now = CACurrentMediaTime()
        guard now - lastAttackTime > 0.08 else { return }
        lastAttackTime = now

        DispatchQueue.main.async { [light] in
            light.impactOccurred(intensity: 0.7)
            light.prepare()
        }
    }

    func collision(intensity: Float) {
        guard isEnabled else { return }
        let now = CACurrentMediaTime()
        guard now - lastCollisionTime > 0.16 else { return }
        lastCollisionTime = now

        let clampedIntensity = CGFloat(clamp(intensity, 0.2, 1))
        DispatchQueue.main.async { [impact] in
            impact.impactOccurred(intensity: clampedIntensity)
            impact.prepare()
        }
    }
}

final class HUDSyncSystem: GameSystem {
    private let eventBus: EventBus
    private var publishAccumulator: Float = 0

    init(eventBus: EventBus) {
        self.eventBus = eventBus
    }

    func update(world: World, time: GameTime) {
        publishAccumulator += time.deltaTime
        guard publishAccumulator >= 1.0 / 15.0 else { return }
        publishAccumulator = 0

        guard let player = world.entitiesWith(PlayerTagComponent.self).first?.0,
              let movement = world.component(of: MovementComponent.self, for: player),
              let combat = world.component(of: CombatComponent.self, for: player),
              let boost = world.component(of: BoostComponent.self, for: player),
              let wanted = world.component(of: WantedComponent.self, for: player)
        else { return }

        eventBus.publish(.playerStats(
            speedKPH: Int(movement.forwardSpeed * 3.6),
            health: max(0, combat.health / combat.maxHealth),
            boost: boost.energy,
            weapon: combat.currentWeapon.kind.rawValue,
            wanted: wanted.level
        ))
    }
}
