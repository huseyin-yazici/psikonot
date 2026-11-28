import SwiftUI

/// Dökümün bir konuşma sırası: aynı kişinin art arda cümleleri.
struct TranscriptTurn: Identifiable {
    let id: Int
    let title: String
    let role: Transcript.Role
    let start: TimeInterval
    var end: TimeInterval
    var text: String

    var color: Color { role.color }
    var anchorID: String { "turn-\(id)" }
}

extension Transcript {
    /// Aynı kişinin 90 saniyeden yakın art arda cümleleri tek paragraf olur.
    func turns() -> [TranscriptTurn] {
        var turns: [TranscriptTurn] = []
        for line in lines {
            let title = title(of: line)
            if let last = turns.last, last.title == title, line.start - last.start < 90 {
                turns[turns.count - 1].text += " " + line.text
                turns[turns.count - 1].end = max(last.end, line.end)
            } else {
                turns.append(TranscriptTurn(id: turns.count, title: title, role: role(of: line),
                                            start: line.start, end: line.end, text: line.text))
            }
        }
        return turns
    }

    /// Kimin ne kadar konuştuğu: konuşma süresinin kişilere göre payı.
    func talkShare() -> [(title: String, color: Color, fraction: Double)] {
        var totals: [String: (Color, Double)] = [:]
        var order: [String] = []
        for line in lines {
            let title = title(of: line)
            if totals[title] == nil { order.append(title) }
            let current = totals[title]?.1 ?? 0
            totals[title] = (role(of: line).color, current + max(0, line.end - line.start))
        }
        let sum = totals.values.map(\.1).reduce(0, +)
        guard sum > 0 else { return [] }
        return order.map { (title: $0, color: totals[$0]!.0, fraction: totals[$0]!.1 / sum) }
    }
}

/// Seansın zaman şeridi: konuşmacıya göre renklenmiş ses dalgası, oynatma ve konuşma payı.
/// Şeride tıklayınca ses o andan çalar ve döküm o satıra kayar.
struct SessionTimeline: View {
    @ObservedObject var player: SessionPlayer
    let transcript: Transcript?
    let fallbackDuration: Double?
    /// Psikolog şeritte bir ana tıkladı (döküm o satıra kaydırılsın).
    let onSeek: (Double) -> Void

    @State private var waveform: [Float]?
    @State private var scrubTime: Double?
    @State private var isHovering = false

    private static let bucketCount = 180

    private var duration: Double {
        if player.duration > 0 { return player.duration }
        return fallbackDuration ?? (transcript?.lines.last?.end ?? 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Button {
                    player.toggle()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 22, height: 22)
                        .contentTransition(.symbolEffect(.replace))
                }
                .pkProminentButtonStyle()
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .disabled(!player.isAvailable)
                .help(player.isPlaying ? "Durdur" : "Dinle")
                .accessibilityLabel(player.isPlaying ? "Kaydı durdur" : "Kaydı dinle")

                Text("\(Formatters.clock(scrubTime ?? player.currentTime)) / \(Formatters.clock(duration))")
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Color.pkMuted)
                    .contentTransition(.numericText())

                Spacer(minLength: 8)

                if let transcript {
                    TalkShareLegend(share: transcript.talkShare())
                }
            }

            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .leading) {
                    Canvas { context, size in
                        draw(in: context, size: size)
                    }
                    if duration > 0 {
                        let time = scrubTime ?? player.currentTime
                        Capsule()
                            .fill(Color.pkInk)
                            .frame(width: 2, height: proxy.size.height + 6)
                            .offset(x: max(0, min(width - 2, width * time / duration - 1)))
                            .opacity(player.isPlaying || time > 0 || scrubTime != nil ? 1 : 0)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            scrubTime = time(at: value.location.x, width: width)
                        }
                        .onEnded { value in
                            let time = time(at: value.location.x, width: width)
                            scrubTime = nil
                            player.play(from: time)
                            onSeek(time)
                        }
                )
                .onHover { isHovering = $0 }
            }
            .frame(height: 44)
            .opacity(player.isAvailable || waveform != nil ? 1 : 0.6)
            .help("Tıklayın: o andan dinleyin")
            .accessibilityElement()
            .accessibilityLabel("Seansın zaman şeridi")
            .accessibilityValue("\(Formatters.clock(player.currentTime)) / \(Formatters.clock(duration))")
            .accessibilityAdjustableAction { direction in
                let step = 15.0
                let target = player.currentTime + (direction == .increment ? step : -step)
                player.seek(to: target)
                onSeek(target)
            }

            if !player.isAvailable, player.duration == 0, waveform == nil {
                Text(player.tracks.isEmpty ? "Ses dosyası bulunamadı." : "Ses dosyası açılamadı.")
                    .font(.pkMeta)
                    .foregroundStyle(Color.pkFaint)
            }
        }
        .padding(14)
        .background(Color.pkFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .task {
            player.load()
            await loadWaveform()
        }
        #if DEBUG
        .task(id: transcript?.lines.count) {
            // Ekran görüntüsünde ses dosyası yok: dökümün süresini ve ortasında bir konumu göster.
            if Self.isSnapshot, player.tracks.isEmpty, let end = transcript?.lines.last?.end {
                player.loadPreview(duration: end + 4, at: 17)
            }
        }
        #endif
    }

    // MARK: - Çizim

    private func draw(in context: GraphicsContext, size: CGSize) {
        let count = Self.bucketCount
        let gap: CGFloat = 2
        let barWidth = max(1, (size.width - gap * CGFloat(count - 1)) / CGFloat(count))
        let roles = bucketRoles(count: count)
        let played = duration > 0 ? (scrubTime ?? player.currentTime) / duration : 0
        let values = waveform ?? placeholder(count: count, roles: roles)

        for index in 0..<count {
            let value = CGFloat(index < values.count ? values[index] : 0)
            let height = max(3, size.height * value)
            let rect = CGRect(
                x: CGFloat(index) * (barWidth + gap),
                y: (size.height - height) / 2,
                width: barWidth,
                height: height
            )
            let color = roles[index]?.color ?? Color.pkFaint
            let isPlayed = Double(index) / Double(count) < played
            let opacity = roles[index] == nil ? 0.35 : (isPlayed || played == 0 ? 0.95 : 0.45)
            context.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2), with: .color(color.opacity(opacity)))
        }
    }

    /// Her parçanın ortasında kim konuşuyor (dökümden).
    private func bucketRoles(count: Int) -> [Transcript.Role?] {
        guard let transcript, duration > 0 else { return Array(repeating: nil, count: count) }
        var roles = [Transcript.Role?](repeating: nil, count: count)
        for line in transcript.lines {
            let first = max(0, Int(line.start / duration * Double(count)))
            let last = min(count - 1, Int(line.end / duration * Double(count)))
            guard first <= last else { continue }
            let role = transcript.role(of: line)
            for index in first...last { roles[index] = role }
        }
        return roles
    }

    /// Ses özeti hazırlanana kadar: konuşma olan yerler orta, sessizlik alçak.
    private func placeholder(count: Int, roles: [Transcript.Role?]) -> [Float] {
        roles.enumerated().map { index, role in
            guard role != nil else { return 0.08 }
            #if DEBUG
            if SessionTimeline.isSnapshot {
                // Ekran görüntüsünde gerçek ses yok; konuşmaya benzer bir dalga çiz.
                return Float(0.35 + 0.6 * abs(sin(Double(index) * 0.9) * cos(Double(index) * 0.23)))
            }
            #endif
            return 0.3
        }
    }

    private func time(at x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else { return 0 }
        return min(max(0, Double(x / width)), 1) * duration
    }

    private func loadWaveform() async {
        let tracks = player.tracks
        let duration = player.duration
        guard !tracks.isEmpty, duration > 0 else { return }
        let count = Self.bucketCount
        let values = await Task.detached(priority: .utility) {
            Waveform.buckets(tracks: tracks, duration: duration, count: count)
        }.value
        pkWithAnimation(.pkFade) { waveform = values }
    }

    #if DEBUG
    static let isSnapshot = ProcessInfo.processInfo.environment["PSIKONOT_SNAPSHOT"] != nil
    #endif
}

/// "● Siz %38  ● Danışan %62"
private struct TalkShareLegend: View {
    let share: [(title: String, color: Color, fraction: Double)]

    var body: some View {
        HStack(spacing: 12) {
            ForEach(share.prefix(4), id: \.title) { item in
                HStack(spacing: 5) {
                    Circle()
                        .fill(item.color)
                        .frame(width: 7, height: 7)
                    Text(item.title)
                        .foregroundStyle(Color.pkMuted)
                    Text("%\(Int((item.fraction * 100).rounded()))")
                        .monospacedDigit()
                        .foregroundStyle(Color.pkInk)
                }
            }
        }
        .font(.system(size: 11, weight: .medium))
        .help("Konuşma süresinin kişilere göre payı")
        .accessibilityElement(children: .combine)
    }
}
