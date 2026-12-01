import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Music focus

struct MusicFocusView: View {
    @ObservedObject var env: AppEnvironment

    private var media: MediaService { env.media }
    private var accent: Color { env.settings.accent.primary }

    var body: some View {
        HStack(spacing: 18) {
            if let track = media.nowPlaying {
                player(track, wide: !env.settings.showLyrics)
                if env.settings.showLyrics {
                    Rectangle()
                        .fill(Color.white.opacity(0.08))
                        .frame(width: 1)
                        .padding(.vertical, 8)
                    LyricsPanel(service: media.lyrics, accent: accent) { time in
                        media.seek(to: time)
                    }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
            } else {
                emptyState
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .onReceive(Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()) { _ in
            media.lyrics.update(position: media.currentPosition)
        }
    }

    // MARK: Artwork

    private var artwork: some View {
        RoundedRectangle(cornerRadius: 15, style: .continuous)
            .fill(Color.white.opacity(0.06))
            .frame(width: 78, height: 78)
            .overlay {
                if let image = media.artwork {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.45))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
            )
    }

    // MARK: Player

    /// With the lyrics hidden the player takes the whole width instead of
    /// leaving the right half of the island empty.
    private func player(_ track: NowPlaying, wide: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            artwork

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.96))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(subtitle(track))
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(Color.white.opacity(0.52))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)

                    if env.settings.showVisualizer {
                        WaveformBars(isAnimating: track.isPlaying, tint: accent, size: 17)
                            .padding(.top, 2)
                    }
                }

                Spacer(minLength: 10)

                HStack(spacing: 9) {
                    Text(track.currentPosition.clockString)
                        .font(DS.mono(10, .medium))
                        .foregroundStyle(Color.white.opacity(0.5))
                        .frame(width: 34, alignment: .leading)

                    Scrubber(progress: track.progress, accent: .white) { fraction in
                        media.seek(to: fraction * track.duration)
                    }

                    Text("-" + max(0, track.duration - track.currentPosition).clockString)
                        .font(DS.mono(10, .medium))
                        .foregroundStyle(Color.white.opacity(0.5))
                        .frame(width: 40, alignment: .trailing)
                }
                .frame(maxWidth: wide ? .infinity : 306)

                Spacer(minLength: 12)

                transport(track, wide: wide)
            }
            .frame(maxWidth: wide ? .infinity : 306, alignment: .leading)
        }
    }

    private func subtitle(_ track: NowPlaying) -> String {
        var parts = [track.artist]
        if !track.album.isEmpty, track.album != track.title { parts.append(track.album) }
        return parts.joined(separator: " — ")
    }

    private func transport(_ track: NowPlaying, wide: Bool) -> some View {
        HStack(spacing: 26) {
            Spacer(minLength: 0)
            Button {
                media.send(track.isAudiobook ? .skipBackward(30) : .previous)
            } label: {
                Image(systemName: track.isAudiobook ? "gobackward.30" : "backward.fill")
                    .font(.system(size: 16, weight: .semibold))
            }
            .buttonStyle(SoftButtonStyle(tint: .white.opacity(0.92)))

            Button {
                media.send(.toggle)
            } label: {
                Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 20, weight: .bold))
                    .frame(width: 26, height: 24)
            }
            .buttonStyle(SoftButtonStyle(tint: .white))

            Button {
                media.send(track.isAudiobook ? .skipForward(30) : .next)
            } label: {
                Image(systemName: track.isAudiobook ? "goforward.30" : "forward.fill")
                    .font(.system(size: 16, weight: .semibold))
            }
            .buttonStyle(SoftButtonStyle(tint: .white.opacity(0.92)))

            Spacer(minLength: 0)

            Button {
                env.store.settings.showLyrics.toggle()
                env.controller?.refreshGeometry()
            } label: {
                Image(systemName: "quote.bubble")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(SoftButtonStyle(tint: .white.opacity(0.45)))

            Button {
                env.controller?.showWings()
            } label: {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .buttonStyle(SoftButtonStyle(tint: .white.opacity(0.45)))
            .help("Back to widgets")

        }
        .frame(maxWidth: wide ? .infinity : 306, alignment: .leading)
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Nothing playing")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.92))
            Text("Start a track in Spotify or Apple Music, or an audiobook in Books.")
                .font(.system(size: 12.5))
                .foregroundStyle(Color.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            HStack(spacing: 8) {
                PillButton(title: "Spotify", symbol: "music.note") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Spotify.app"))
                }
                PillButton(title: "Music", symbol: "music.note.list") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Music.app"))
                }
                PillButton(title: "Books", symbol: "book.closed") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Books.app"))
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PillButton: View {
    var title: String
    var symbol: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
                Text(title).font(DS.label(11, .medium))
            }
            .foregroundStyle(DS.primary.opacity(0.86))
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.white.opacity(0.08)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.09), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }
}

struct Scrubber: View {
    var progress: Double
    var accent: Color = .white
    var onSeek: (Double) -> Void

    @State private var dragging = false
    @State private var draft: Double = 0

    var body: some View {
        GeometryReader { geo in
            let shown = dragging ? draft : min(1, max(0, progress))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.18))
                    .frame(height: dragging ? 4 : 3)
                Capsule()
                    .fill(accent.opacity(0.95))
                    .frame(width: max(0, shown) * geo.size.width, height: dragging ? 4 : 3)
            }
            .frame(height: 12, alignment: .center)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        dragging = true
                        draft = min(1, max(0, value.location.x / max(1, geo.size.width)))
                    }
                    .onEnded { _ in
                        dragging = false
                        onSeek(draft)
                    }
            )
        }
        .frame(height: 12)
        .animation(.easeOut(duration: 0.15), value: dragging)
    }
}

struct LyricsPanel: View {
    @ObservedObject var service: LyricsService
    var accent: Color
    /// Called with the timestamp of a tapped line so the player can jump there.
    var onSeek: ((TimeInterval) -> Void)?

    @State private var hoveredLine: UUID?

    var body: some View {
        Group {
            switch service.state {
            case .available(let lines, let plain):
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 9) {
                            ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                                lyricLine(index: index, line: line, clickable: !plain)
                                    .id(line.id)
                            }
                            Color.clear.frame(height: 40)
                        }
                        .padding(.trailing, 6)
                    }
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .white, location: 0.14),
                                .init(color: .white, location: 0.82),
                                .init(color: .clear, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .onChange(of: service.currentIndex) { _, index in
                        guard index >= 0, index < lines.count else { return }
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
                            proxy.scrollTo(lines[index].id, anchor: .center)
                        }
                    }
                    .onAppear {
                        if service.currentIndex >= 0, service.currentIndex < lines.count {
                            proxy.scrollTo(lines[service.currentIndex].id, anchor: .center)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        if plain {
                            Text("Timing unavailable")
                                .font(DS.label(9, .semibold))
                                .foregroundStyle(DS.tertiary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.black.opacity(0.4)))
                                .offset(y: -2)
                        }
                    }
                }
            case .loading:
                VStack(alignment: .leading, spacing: 8) {
                    Text("Lyrics")
                        .font(DS.label(9, .bold))
                        .tracking(0.9)
                        .foregroundStyle(DS.tertiary)
                    ProgressView()
                        .controlSize(.small)
                    Spacer(minLength: 0)
                }
            case .instrumental:
                message("Instrumental", detail: "No lyrics for this track")
            case .unavailable:
                message("No lyrics found", detail: "LRCLIB has nothing for this track")
            case .idle:
                message("Lyrics", detail: "Play something to see them here")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func lyricLine(index: Int, line: LyricLine, clickable: Bool) -> some View {
        let isCurrent = index == service.currentIndex
        let isHovered = hoveredLine == line.id
        let label = Text(line.text.isEmpty ? " " : line.text)
            .font(DS.label(isCurrent ? 15 : 13.5, isCurrent ? .semibold : .medium))
            .foregroundStyle(color(for: index))
            .lineSpacing(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 1)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(isHovered && clickable && !isCurrent ? 0.05 : 0))
            )
            .contentShape(Rectangle())

        if clickable, let onSeek {
            Button {
                onSeek(line.time)
            } label: {
                label
            }
            .buttonStyle(.plain)
            .onHover { inside in
                hoveredLine = inside ? line.id : (hoveredLine == line.id ? nil : hoveredLine)
            }
            .help("Jump to \(line.time.clockString)")
        } else {
            label
        }
    }

    private func color(for index: Int) -> Color {
        if index == service.currentIndex { return .white }
        if index < service.currentIndex { return Color.white.opacity(0.30) }
        return Color.white.opacity(0.48)
    }

    private func message(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(DS.label(13, .semibold))
                .foregroundStyle(DS.secondary)
            Text(detail)
                .font(DS.label(11))
                .foregroundStyle(DS.tertiary)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Shelf

struct ShelfView: View {
    @ObservedObject var env: AppEnvironment

    private var shelf: ShelfService { env.shelf }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Shelf")
                    .font(DS.label(11, .semibold))
                    .foregroundStyle(DS.secondary)
                Text("\(shelf.items.count)")
                    .font(DS.mono(9.5, .semibold))
                    .foregroundStyle(DS.tertiary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                Spacer()
                if !shelf.items.isEmpty {
                    Button("Clear") { shelf.clear() }
                        .buttonStyle(SoftButtonStyle(tint: .white.opacity(0.6)))
                        .font(DS.label(10))
                }
            }
            .padding(.horizontal, 20)

            if shelf.items.isEmpty {
                dropHint
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(shelf.items) { item in
                            ShelfTile(item: item, shelf: shelf)
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var dropHint: some View {
        VStack(spacing: 6) {
            Image(systemName: "tray.and.arrow.down")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(DS.tertiary)
            Text("Drop files here")
                .font(DS.label(12, .medium))
                .foregroundStyle(DS.secondary)
            Text("Drop onto the notch any time")
                .font(DS.label(10))
                .foregroundStyle(DS.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    env.ui.draggingFileOverNotch ? Color.white.opacity(0.34) : Color.white.opacity(0.10),
                    style: StrokeStyle(lineWidth: 1.2, dash: [5, 5])
                )
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
        )
    }
}

struct ShelfTile: View {
    var item: ShelfItem
    @ObservedObject var shelf: ShelfService
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 4) {
            Group {
                if let icon = item.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } else {
                    Image(systemName: "doc")
                        .font(.system(size: 20))
                        .foregroundStyle(DS.secondary)
                }
            }
            .frame(width: 38, height: 38)

            Text(item.name)
                .font(DS.label(9, .medium))
                .foregroundStyle(DS.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 68)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(hovering ? 0.10 : 0.055))
        )
        .overlay(alignment: .topTrailing) {
            if hovering {
                Button {
                    shelf.remove(item)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(3.5)
                        .background(Circle().fill(Color.black.opacity(0.6)))
                }
                .buttonStyle(.plain)
                .offset(x: 4, y: -4)
            }
        }
        .onHover { hovering = $0 }
        .onTapGesture { shelf.reveal(item) }
        .contextMenu {
            Button("Reveal in Finder") { shelf.reveal(item) }
            Button("AirDrop") { shelf.airDrop(item) }
            Divider()
            Button("Remove") { shelf.remove(item) }
        }
    }
}

// MARK: - Drop handling

extension NotchRootView {
    func handleDrop(_ providers: [NSItemProvider], into env: AppEnvironment, targeted: Binding<Bool>) -> Bool {
        guard !providers.isEmpty else { return false }
        let group = DispatchGroup()
        var urls: [URL] = []
        let lock = NSLock()

        for provider in providers {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                var url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let direct = item as? URL {
                    url = direct
                } else if let string = item as? String {
                    url = URL(string: string)
                }
                if let url {
                    lock.lock()
                    urls.append(url)
                    lock.unlock()
                }
            }
        }

        group.notify(queue: .main) {
            guard !urls.isEmpty else { return }
            env.shelf.add(urls: urls)
            env.controller?.showShelf()
            targeted.wrappedValue = false
        }
        return true
    }
}
