import SwiftUI
import UniformTypeIdentifiers

struct NotchRootView: View {
    @ObservedObject var env: AppEnvironment

    private var dropTargeted: Binding<Bool> {
        Binding(
            get: { env.ui.draggingFileOverNotch },
            set: { targeted in
                env.ui.draggingFileOverNotch = targeted
                if targeted, env.ui.mode == .collapsed {
                    env.controller?.showShelf()
                }
            }
        )
    }

    var body: some View {
        NotchSurface(env: env)
            .padding(NotchController.shadowPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea()
            .environment(\.colorScheme, .dark)
            .onDrop(of: [UTType.fileURL], isTargeted: dropTargeted) { providers in
                handleDrop(providers, into: env, targeted: dropTargeted)
            }
    }
}

struct NotchSurface: View {
    @ObservedObject var env: AppEnvironment

    private var settings: NotchSettings { env.settings }
    private var mode: NotchMode { env.ui.mode }

    private var radius: CGFloat {
        if mode == .collapsed {
            return CGFloat(settings.notchHeight) * 0.5
        }
        return CGFloat(settings.cornerRadius)
    }

    private var shape: NotchShape { NotchShape(bottomRadius: radius) }

    var body: some View {
        ZStack(alignment: .top) {
            shadowLayer
            if mode == .collapsed {
                collapsedSurface
            } else {
                expandedSurface
            }
        }
        .animation(.spring(response: settings.springResponse, dampingFraction: settings.springDamping), value: mode)
        .animation(.easeInOut(duration: 0.22), value: radius)
    }

    private var shadowLayer: some View {
        shape
            .stroke(Color.black.opacity(0.55), lineWidth: 12)
            .blur(radius: 16)
            .offset(y: 7)
            .opacity(settings.shadowStrength)
            .allowsHitTesting(false)
    }

    private var collapsedSurface: some View {
        ZStack(alignment: .top) {
            shape.fill(Color.black)
            shape.fill(
                LinearGradient(
                    colors: [Color.white.opacity(0.028), Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            CollapsedContent(env: env)
                .clipShape(shape)

            if let hud = env.ui.hud, env.ui.hudVisible {
                HUDOverlay(payload: hud, accent: settings.accent)
                    .clipShape(shape)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }
        .overlay(
            shape.stroke(Color.white.opacity(0.075), lineWidth: 0.8)
        )
        .contentShape(shape)
        .onTapGesture {
            if env.store.settings.clickToExpand {
                env.controller?.toggle()
            }
        }
    }

    private var expandedSurface: some View {
        ZStack(alignment: .top) {
            DS.island
            LinearGradient(
                colors: [Color.white.opacity(0.028), Color.clear],
                startPoint: .top,
                endPoint: UnitPoint(x: 0.5, y: 0.35)
            )
            if settings.grainEnabled {
                GrainOverlay(opacity: 0.012)
            }

            switch mode {
            case .wings:
                WingsContent(env: env)
                    .padding(.top, 0)
            case .music:
                MusicFocusView(env: env)
            case .shelf:
                ShelfView(env: env)
            case .timer:
                TimerSetupView(env: env)
            case .collapsed:
                EmptyView()
            }

            if let hud = env.ui.hud, env.ui.hudVisible, mode != .collapsed {
                VStack {
                    HUDOverlay(payload: hud, accent: settings.accent)
                        .padding(.top, 8)
                    Spacer(minLength: 0)
                }
                .transition(.opacity)
            }
        }
        .clipShape(shape)
        .overlay(
            shape.stroke(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.18 * settings.borderGlow + 0.03),
                        Color.white.opacity(0.03)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.8
            )
        )
    }
}
