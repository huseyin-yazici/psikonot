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

/// Seans detayındaki "Metin dökümü" bölümü: modeli indirme, ilerleme, döküm.
struct TranscriptSection: View {
    @ObservedObject var transcription: TranscriptionService
    let saved: SavedSession
    @State private var copied = false

    var body: some View {
        let transcript = transcription.transcript(for: saved)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Metin dökümü")
                    .font(.headline)
                    .foregroundStyle(Color.pkInk)
                Spacer()
                if let transcript {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(transcript.plainText, forType: .string)
                        copied = true
                    } label: {
                        Label(copied ? "Kopyalandı" : "Kopyala", systemImage: copied ? "checkmark" : "doc.on.doc")
                            .font(.callout)
                    }
                    .buttonStyle(.textLink)
                    .help("Metin dökümünü panoya kopyala")
                }
            }

            Group {
                if let transcript {
                    VStack(alignment: .leading, spacing: 16) {
                        if transcript.speakerIndices.count > 1 {
                            SpeakerRoleRow(transcript: transcript) { index in
                                transcription.setTherapist(index, for: saved)
                            }
                            Divider()
                        }
                        TranscriptList(transcript: transcript)
                    }
                } else if let job = transcription.jobs[saved.id] {
                    JobStatus(job: job) { transcription.enqueue(saved) }
                } else {
                    ModelGate(transcription: transcription) {
                        Button {
                            transcription.enqueue(saved)
                        } label: {
                            Label("Metne çevir", systemImage: "text.bubble")
                        }
                        .buttonStyle(ProminentButtonStyle())
                        .frame(maxWidth: 220)
                    }
                }
            }
            .card()
        }
        .onChange(of: saved.id) { _, _ in copied = false }
    }
}

private struct TranscriptList: View {
    let transcript: Transcript

    var body: some View {
        if transcript.lines.isEmpty {
            Text("Kayıtta anlaşılır bir konuşma bulunamadı.")
                .font(.callout)
                .foregroundStyle(Color.pkMuted)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(transcript.lines) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(Formatters.clock(line.start))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(Color.pkMuted)
                            .frame(width: 42, alignment: .leading)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(transcript.title(of: line))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(transcript.role(of: line).color)
                            Text(line.text)
                                .foregroundStyle(Color.pkInk)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                    }
                }
                Divider()
                Label("Bu Mac'te çevrildi, ses dışarı çıkmadı. Hatalar olabilir; notta kullanmadan önce kontrol edin.",
                      systemImage: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(Color.pkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Konuşmacı ayrımında psikoloğun hangi kişi olduğunu seçtirir. Tahmin soru sayısına
/// dayanır; yanlışsa psikolog tek tıkla düzeltir.
private struct SpeakerRoleRow: View {
    let transcript: Transcript
    let select: (Int) -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "person.2.wave.2")
                .font(.system(size: 12))
                .foregroundStyle(Color.pkAccent)
                .frame(width: 28, height: 28)
                .background(Color.pkAccentSoft, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("Konuşmacılar sesten ayrıldı")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Color.pkInk)
                Text("\(transcript.speakerIndices.count) kişi bulundu. Hangisinin siz olduğunu kontrol edin.")
                    .font(.caption)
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

    /// "Kişi A: “Dinliyorum. Ne var aklında…”"
    private func label(for index: Int) -> String {
        let first = transcript.lines.first { $0.speakerIndex == index }?.text ?? ""
        let snippet = first.count > 28 ? String(first.prefix(28)) + "…" : first
        return "Siz: \(Transcript.personName(index)) · “\(snippet)”"
    }
}

private struct JobStatus: View {
    let job: TranscriptionService.Job
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if case let .failed(message) = job.phase {
                Label("Çeviri tamamlanamadı.", systemImage: "exclamationmark.circle.fill")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Color.pkDanger)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Color.pkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Tekrar dene", action: retry)
                    .buttonStyle(.textLink)
            } else {
                HStack {
                    Text(job.phase.title)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Color.pkInk)
                    Spacer()
                    if case .transcribing = job.phase {
                        Text("%\(Int(job.progress * 100))")
                            .font(.callout)
                            .monospacedDigit()
                            .foregroundStyle(Color.pkMuted)
                    }
                }
                if case .transcribing = job.phase {
                    ProgressView(value: job.progress)
                        .tint(.pkAccent)
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(.pkAccent)
                }
                Text(job.phase == .loadingModel
                     ? "İlk seferde macOS modeli bu Mac için hazırlar; birkaç dakika sürebilir."
                     : "Bu Mac'te çevriliyor, ses dışarı çıkmıyor. 50 dakikalık bir seans birkaç dakika sürer.")
                    .font(.caption)
                    .foregroundStyle(Color.pkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Model yoksa indirme, indiriliyorsa ilerleme; hazırsa verilen içerik.
struct ModelGate<Ready: View>: View {
    @ObservedObject var transcription: TranscriptionService
    @ViewBuilder let ready: () -> Ready

    var body: some View {
        switch transcription.modelState {
        case .notDownloaded:
            VStack(alignment: .leading, spacing: 10) {
                Text("Metne çevirme için Türkçe konuşma modeli gerekiyor.")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Color.pkInk)
                Text("Model bir kez indirilir (\(transcription.downloadSizeText)) ve bu Mac'te çalışır. Seans sesleri hiçbir sunucuya gönderilmez.")
                    .font(.caption)
                    .foregroundStyle(Color.pkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    Task { await transcription.downloadModel() }
                } label: {
                    Label("Modeli indir (\(transcription.downloadSizeText))", systemImage: "arrow.down.circle")
                }
                .buttonStyle(ProminentButtonStyle())
                .frame(maxWidth: 260)
            }
        case let .downloading(fraction):
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Model indiriliyor")
                        .font(.callout.weight(.medium))
                    Spacer()
                    Text("%\(Int(fraction * 100))")
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(Color.pkMuted)
                }
                ProgressView(value: fraction)
                    .tint(.pkAccent)
            }
        case let .failed(message):
            VStack(alignment: .leading, spacing: 8) {
                Label(message, systemImage: "exclamationmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(Color.pkDanger)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Tekrar dene") { Task { await transcription.downloadModel() } }
                    .buttonStyle(.textLink)
            }
        case .onDisk, .loading, .loaded:
            ready()
        }
    }
}

/// Yeni seans ekranındaki model satırı.
struct ModelStatusRow: View {
    @ObservedObject var transcription: TranscriptionService

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "text.bubble")
                .font(.system(size: 12))
                .foregroundStyle(Color.pkAccent)
                .frame(width: 28, height: 28)
                .background(Color.pkAccentSoft, in: Circle())
            VStack(alignment: .leading, spacing: 6) {
                Text("Türkçe konuşma modeli")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.pkInk)
                ModelGate(transcription: transcription) {
                    Text(transcription.modelState == .loaded
                         ? "Hazır. Seans bitince metne çevirme kendiliğinden başlar."
                         : "İndirildi. Seans bitince metne çevirme kendiliğinden başlar.")
                        .font(.caption)
                        .foregroundStyle(Color.pkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
    }
}
