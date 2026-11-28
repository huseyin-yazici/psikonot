import AppKit
import SwiftUI

extension Transcript.Role {
    var color: Color {
        switch self {
        case .therapist: return .pkAccent
        case .client: return .pkClient
        case .other: return .pkMuted
        }
    }
}

extension TranscriptionService.Job.Phase {
    var title: String {
        switch self {
        case .queued: return "Sırada bekliyor"
        case .loadingModel: return "Model hazırlanıyor"
        case let .transcribing(speaker):
            switch speaker {
            case .therapist: return "Sizin kanalınız çevriliyor"
            case .client: return "Danışan kanalı çevriliyor"
            case .room: return "Kayıt çevriliyor"
            }
        case .separatingSpeakers: return "Konuşmacılar ayrılıyor"
        case .failed: return "Çevrilemedi"
        }
    }
}

/// Belgedeki "Döküm" bölümü: modeli indirme, ilerleme ya da döküm.
struct TranscriptSection: View {
    @ObservedObject var transcription: TranscriptionService
    let saved: SavedSession
    /// Seansın oynatıcısı: çalan satır vurgulanır, zamana tıklayınca o andan çalar.
    var player: SessionPlayer?
    @State private var copied = false

    var body: some View {
        let transcript = transcription.transcript(for: saved)
        DocSection("Döküm", trailing: {
            if let transcript {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(transcript.plainText, forType: .string)
                    pkWithAnimation(.pkFade) { copied = true }
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        pkWithAnimation(.pkFade) { copied = false }
                    }
                } label: {
                    Label(copied ? "Kopyalandı" : "Kopyala", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.textLink)
                .help("Metin dökümünü panoya kopyala")
            }
        }) {
            ZStack(alignment: .topLeading) {
                content(transcript)
                    .transition(.pkRise)
            }
            .pkAnimation(.pkSpring, value: stateKey)
        }
        .onChange(of: saved.id) { _, _ in copied = false }
    }

    /// Bölümün hangi hâlde olduğu; hâl değişince içerik çapraz geçer.
    private var stateKey: String {
        if transcription.transcript(for: saved) != nil { return "done" }
        if let job = transcription.jobs[saved.id] {
            if case .failed = job.phase { return "failed" }
            return "job"
        }
        switch transcription.modelState {
        case .notDownloaded: return "model-missing"
        case .downloading: return "model-downloading"
        case .failed: return "model-failed"
        case .onDisk, .loading, .loaded: return "ready"
        }
    }

    @ViewBuilder
    private func content(_ transcript: Transcript?) -> some View {
            if let transcript {
                VStack(alignment: .leading, spacing: 20) {
                    if transcript.speakerIndices.count > 1 {
                        SpeakerRoleRow(transcript: transcript) { index in
                            transcription.setTherapist(index, for: saved)
                        }
                    }
                    if let player {
                        PlayingTranscriptList(transcript: transcript, player: player)
                    } else {
                        TranscriptList(transcript: transcript, activeTurnID: nil, play: nil)
                    }
                }
            } else if let job = transcription.jobs[saved.id] {
                JobStatus(job: job, isThrottled: transcription.keepLoaded) { transcription.enqueue(saved) }
            } else {
                ModelGate(transcription: transcription) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Bu seans henüz metne çevrilmedi.")
                            .font(.pkBody)
                            .foregroundStyle(Color.pkMuted)
                        Button {
                            transcription.enqueue(saved)
                        } label: {
                            Label("Metne çevir", systemImage: "text.bubble")
                        }
                        .pkProminentButtonStyle()
                    }
                }
            }
    }
}

/// Oynatıcıyı izleyip çalan konuşma sırasını bulan ara katman.
private struct PlayingTranscriptList: View {
    let transcript: Transcript
    @ObservedObject var player: SessionPlayer

    var body: some View {
        let turns = transcript.turns()
        let time = player.currentTime
        let active = player.isPlaying || time > 0
            ? turns.last(where: { $0.start <= time + 0.2 && time <= $0.end + 1.5 })?.id
            : nil
        TranscriptList(transcript: transcript, activeTurnID: active) { start in
            player.play(from: start)
        }
    }
}

/// Döküm, bir senaryo gibi: aynı kişinin art arda cümleleri tek paragraf olur.
/// Zaman etiketine tıklayınca ses o andan çalar; çalan paragrafın solunda renkli çizgi.
private struct TranscriptList: View {
    let transcript: Transcript
    let activeTurnID: Int?
    let play: ((TimeInterval) -> Void)?

    var body: some View {
        if transcript.lines.isEmpty {
            Text("Kayıtta anlaşılır bir konuşma bulunamadı.")
                .font(.pkBody)
                .foregroundStyle(Color.pkMuted)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(transcript.turns()) { turn in
                    TurnRow(turn: turn, isActive: turn.id == activeTurnID, play: play)
                        .id(turn.anchorID)
                        // İlk ekrandaki paragraflar sırayla belirir; sonrakiler beklemez.
                        .pkAppear(delay: 0.03 * Double(min(turn.id, 10)), offset: 6)
                }
                Label("Bu Mac'te çevrildi, ses dışarı çıkmadı. Hatalar olabilir; notta kullanmadan önce kontrol edin.",
                      systemImage: "lock.fill")
                    .font(.pkMeta)
                    .foregroundStyle(Color.pkFaint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
        }
    }
}

private struct TurnRow: View {
    let turn: TranscriptTurn
    let isActive: Bool
    let play: ((TimeInterval) -> Void)?
    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(turn.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(turn.color)
                if let play {
                    Button {
                        play(turn.start)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 8, weight: .bold))
                                .opacity(isHovering || isActive ? 1 : 0)
                            Text(Formatters.clock(turn.start))
                                .monospacedDigit()
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(isHovering || isActive ? Color.pkAccent : Color.pkFaint)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Bu andan dinle")
                    .accessibilityLabel("\(Formatters.clock(turn.start)) anından dinle")
                } else {
                    Text(Formatters.clock(turn.start))
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Color.pkFaint)
                }
            }
            Text(turn.text)
                .font(.pkBody)
                .lineSpacing(pkBodyLineSpacing)
                .foregroundStyle(Color.pkInk)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(.vertical, 6)
        .padding(.leading, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .leading) {
            // Çalan paragraf: solda konuşmacı renginde ince çizgi, hafif zemin.
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(turn.color.opacity(isActive ? 0.08 : 0))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(turn.color)
                        .frame(width: 3)
                        .padding(.vertical, 6)
                        .opacity(isActive ? 1 : 0)
                }
        }
        .padding(.leading, -12)
        .onHover { isHovering = $0 }
        .pkAnimation(.pkFade, value: isActive)
        .pkAnimation(.pkFade, value: isHovering)
    }
}

/// Konuşmacı ayrımında psikoloğun hangi kişi olduğunu seçtirir. Tahmin soru sayısına
/// dayanır; yanlışsa psikolog tek tıkla düzeltir.
private struct SpeakerRoleRow: View {
    let transcript: Transcript
    let select: (Int) -> Void

    var body: some View {
        Callout(systemImage: "person.2.wave.2") {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(transcript.speakerIndices.count) kişi sesten ayrıldı")
                        .fontWeight(.semibold)
                    Text("Hangisinin siz olduğunu kontrol edin.")
                        .font(.pkMeta)
                        .foregroundStyle(Color.pkMuted)
                }
                Spacer()
                Picker("Siz", selection: Binding(
                    get: { transcript.therapistSpeakerIndex ?? -1 },
                    set: { select($0) }
                )) {
                    ForEach(transcript.speakerIndices, id: \.self) { index in
                        Text(label(for: index)).tag(index)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
                .help("Kayıtta sizin sesiniz hangisi?")
            }
        }
    }

    /// "Siz: Kişi A · “Dinliyorum. Ne var aklında…”"
    private func label(for index: Int) -> String {
        let first = transcript.lines.first { $0.speakerIndex == index }?.text ?? ""
        let snippet = first.count > 28 ? String(first.prefix(28)) + "…" : first
        return "Siz: \(Transcript.personName(index)) · “\(snippet)”"
    }
}

private struct JobStatus: View {
    let job: TranscriptionService.Job
    /// Başka bir seans kaydediliyor; çeviri yavaş ilerler.
    var isThrottled = false
    let retry: () -> Void

    var body: some View {
        if case let .failed(message) = job.phase {
            Callout(tone: .danger) {
                Text("Çeviri tamamlanamadı.")
                    .fontWeight(.semibold)
                Text(message)
                    .font(.pkMeta)
                    .foregroundStyle(Color.pkMuted)
                Button("Tekrar dene", action: retry)
                    .buttonStyle(.textLink)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(job.phase.title)
                        .font(.pkBody)
                        .foregroundStyle(Color.pkInk)
                        .contentTransition(.opacity)
                        .pkAnimation(.pkFade, value: job.phase.title)
                    Spacer()
                    if case .transcribing = job.phase {
                        Text("%\(Int(job.progress * 100))")
                            .font(.pkMeta)
                            .monospacedDigit()
                            .foregroundStyle(Color.pkMuted)
                            .contentTransition(.numericText())
                            .pkAnimation(.pkFade, value: Int(job.progress * 100))
                    }
                }
                if case .transcribing = job.phase {
                    ProgressView(value: job.progress)
                        .tint(.pkAccent)
                        .pkAnimation(.easeOut(duration: 0.4), value: job.progress)
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(.pkAccent)
                }
                Text(statusDetail)
                    .font(.pkMeta)
                    .foregroundStyle(Color.pkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
        }
    }

    private var statusDetail: String {
        if job.phase == .loadingModel {
            return "İlk seferde macOS modeli bu Mac için hazırlar; birkaç dakika sürebilir."
        }
        if isThrottled {
            return "Şu an başka bir seans kaydediliyor. Kayıt aksamasın diye çeviri yavaş ilerler."
        }
        return "Bu Mac'te çevriliyor, ses dışarı çıkmıyor. 50 dakikalık bir seans birkaç dakika sürer. Bu sırada notlarınızı yazabilirsiniz."
    }
}

/// Model yoksa indirme, indiriliyorsa ilerleme; hazırsa verilen içerik.
struct ModelGate<Ready: View>: View {
    @ObservedObject var transcription: TranscriptionService
    @ViewBuilder let ready: () -> Ready

    var body: some View {
        switch transcription.modelState {
        case .notDownloaded:
            Callout(systemImage: "arrow.down.circle") {
                Text("Metne çevirme için Türkçe konuşma modeli gerekiyor.")
                    .fontWeight(.semibold)
                Text("Model bir kez indirilir (\(transcription.downloadSizeText)) ve bu Mac'te çalışır. Seans sesleri hiçbir sunucuya gönderilmez.")
                    .font(.pkMeta)
                    .foregroundStyle(Color.pkMuted)
                Button("Modeli indir (\(transcription.downloadSizeText))") {
                    Task { await transcription.downloadModel() }
                }
                .pkProminentButtonStyle()
                .padding(.top, 4)
            }
        case let .downloading(fraction):
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Model indiriliyor")
                        .font(.pkBody)
                    Spacer()
                    Text("%\(Int(fraction * 100))")
                        .font(.pkMeta)
                        .monospacedDigit()
                        .foregroundStyle(Color.pkMuted)
                }
                ProgressView(value: fraction)
                    .tint(.pkAccent)
                    .pkAnimation(.easeOut(duration: 0.4), value: fraction)
            }
        case let .failed(message):
            Callout(tone: .danger) {
                Text(message)
                Button("Tekrar dene") { Task { await transcription.downloadModel() } }
                    .buttonStyle(.textLink)
            }
        case .onDisk, .loading, .loaded:
            ready()
        }
    }
}

/// Yeni seans sayfasındaki model satırı.
struct ModelStatusRow: View {
    @ObservedObject var transcription: TranscriptionService

    var body: some View {
        ModelGate(transcription: transcription) {
            Label(transcription.modelState == .loaded
                  ? "Türkçe konuşma modeli hazır."
                  : "Türkçe konuşma modeli bu Mac'te yüklü.",
                  systemImage: "checkmark.circle.fill")
                .font(.pkMeta)
                .foregroundStyle(Color.pkMuted)
        }
    }
}
