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

    private var glassStrength: Double { settings.resolvedGlassStrength }

    /// Solid black by default. Liquid glass puts a live backdrop blur behind the
    /// surface: the blur fades in with `glassStrength`, so the left end of the
    /// slider is glass you see straight through and the right end is heavy frost.
    /// A dark scrim rides the same slider to keep white type readable.
    @ViewBuilder
    private var backgroundLayer: some View {
        switch settings.resolvedBackground {
        case .black:
            Color.black
        case .glass:
            ZStack {
                GlassBackground(material: .underWindowBackground, blending: .behindWindow)
                    .opacity(0.10 + 0.90 * glassStrength)
                Color.black.opacity(0.08 + 0.34 * glassStrength)
            }
        }
    }

    /// Where the blur really cannot go, the edge does the work: Liquid Glass
    /// catches light along its rim, which is what makes it read as a thick,
    /// refracting pane rather than a flat tint.
    private var glassLens: some View {
        shape
            .stroke(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.14 + 0.34 * glassStrength),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: UnitPoint(x: 0.5, y: 0.6)
                ),
                lineWidth: 1.1
            )
            .blendMode(.plusLighter)
            .allowsHitTesting(false)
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
            backgroundLayer.clipShape(shape)
            shape.fill(
                LinearGradient(
                    colors: [Color.white.opacity(0.028), Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            CollapsedContent(env: env)
                // Clear glass can sit over a bright wallpaper, so the type gets a
                // soft drop shadow of its own in that mode.
                .shadow(
                    color: settings.resolvedBackground == .glass ? Color.black.opacity(0.45) : .clear,
                    radius: settings.resolvedBackground == .glass ? 2.5 : 0,
                    y: 0.5
                )
                .clipShape(shape)

            if let hud = env.ui.hud, env.ui.hudVisible {
                HUDOverlay(payload: hud, accent: settings.accent)
                    .clipShape(shape)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }
        .overlay(
            ZStack {
                shape.stroke(Color.white.opacity(0.075), lineWidth: 0.8)
                if settings.resolvedBackground == .glass {
                    glassLens
                }
            }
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
            backgroundLayer
            LinearGradient(
                colors: [Color.white.opacity(0.028), Color.clear],
                startPoint: .top,
                endPoint: UnitPoint(x: 0.5, y: 0.35)
            )
            if settings.grainEnabled {
                GrainOverlay(opacity: 0.012)
            }

            Group {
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
            }
            .shadow(
                color: settings.resolvedBackground == .glass ? Color.black.opacity(0.45) : .clear,
                radius: settings.resolvedBackground == .glass ? 2.5 : 0,
                y: 0.5
            )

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
            ZStack {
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
                if settings.resolvedBackground == .glass {
                    glassLens
                }
            }
        )
    }
}
