import SwiftUI

/// Kaydedilmiş bir seansın ayrıntıları.
struct SessionDetailView: View {
    @EnvironmentObject private var session: SessionController
    let saved: SavedSession

    @StateObject private var playback = AudioPlayback()
    @State private var notes: String
    @State private var confirmTrash = false

    init(saved: SavedSession) {
        self.saved = saved
        _notes = State(initialValue: saved.record.therapistNotes ?? "")
    }

    private var record: SessionRecord { saved.record }

    /// Not taslağının başlıkları (docs/proje-dosyasi.md, bölüm 3).
    private static let draftSections = [
        "Danışanın getirdiği konu",
        "Gözlemler",
        "Uygulanan teknikler",
        "Verilen ev ödevi",
        "Risk notu (varsa)",
        "Bir sonraki seansın planı",
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header

                DetailPipeline(transcription: session.transcription, saved: saved)
                    .card()

                TranscriptSection(transcription: session.transcription, saved: saved)

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "Kayıtlar")
                    VStack(spacing: 14) {
                        switch record.mode {
                        case .online:
                            AudioFileRow(playback: playback, channel: .therapist, url: saved.microphoneURL)
                            AudioFileRow(playback: playback, channel: .client, url: saved.clientURL)
                        case .inPerson:
                            AudioFileRow(playback: playback, channel: .therapist, url: saved.microphoneURL,
                                         title: "Oda · mikrofon")
                        case .imported:
                            AudioFileRow(playback: playback, channel: .therapist, url: saved.primaryAudioURL,
                                         title: "İçe aktarılan kayıt")
                        }
                    }
                    .card()
                    if !record.isComplete {
                        Text("Seans düzgün kapanmadığı için ses dosyası okunamayabilir.")
                            .font(.caption)
                            .foregroundStyle(Color.pkWarning)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: "Seans notlarınız", detail: "Otomatik kaydedilir")
                    TextEditor(text: $notes)
                        .font(.body)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(minHeight: 120)
                        .background(Color.pkSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.pkLine))
                        .overlay(alignment: .topLeading) {
                            if notes.isEmpty {
                                Text("Bu seansla ilgili not ekleyin.")
                                    .foregroundStyle(Color.pkMuted.opacity(0.7))
                                    .padding(.horizontal, 15)
                                    .padding(.vertical, 10)
                                    .allowsHitTesting(false)
                            }
                        }
                        .accessibilityLabel("Seans notlarınız")
                        .onChange(of: notes) { _, newValue in
                            session.updateNotes(newValue, for: saved.id)
                        }
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "Not taslağı")
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "text.badge.star")
                                .foregroundStyle(Color.pkAccent)
                            Text("Yakında: taslak, metin dökümünden bu başlıklarla otomatik hazırlanacak. Siz kontrol edip onaylamadan hiçbir yere kaydedilmeyecek.")
                                .font(.callout)
                                .foregroundStyle(Color.pkInk)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Self.draftSections, id: \.self) { title in
                                HStack {
                                    Text(title)
                                        .font(.callout)
                                        .foregroundStyle(Color.pkMuted)
                                    Spacer()
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(Color.pkLine.opacity(0.7))
                                        .frame(width: 90, height: 6)
                                        .accessibilityHidden(true)
                                }
                                .padding(.vertical, 9)
                                if title != Self.draftSections.last {
                                    Divider()
                                }
                            }
                        }
                        Text("Psikonot teşhis koymaz, tedavi önermez; yalnızca seansta konuşulanları belgeler.")
                            .font(.caption)
                            .foregroundStyle(Color.pkMuted)
                    }
                    .card()
                }
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(.horizontal, 40)
            .padding(.vertical, 36)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(record.title)
        .toolbar {
            ToolbarItemGroup {
                Button {
                    session.reveal(saved)
                } label: {
                    Label("Finder'da göster", systemImage: "folder")
                }
                .help("Finder'da göster")

                Button(role: .destructive) {
                    confirmTrash = true
                } label: {
                    Label("Çöp Kutusu'na taşı", systemImage: "trash")
                }
                .help("Çöp Kutusu'na taşı")
            }
        }
        .confirmationDialog(
            "\(record.title) seansı Çöp Kutusu'na taşınsın mı?",
            isPresented: $confirmTrash
        ) {
            Button("Çöp Kutusu'na taşı", role: .destructive) {
                playback.stop()
                session.moveToTrash(saved)
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("\(Formatters.shortDate(record.startedAt)) \(Formatters.time(record.startedAt)) tarihli seansın ses dosyaları ve notları Çöp Kutusu'na taşınır. Çöp Kutusu boşaltılana kadar geri alabilirsiniz.")
        }
        .onDisappear { playback.stop() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(record.title)
                    .font(.pkTitle(28))
                    .foregroundStyle(Color.pkInk)
                if !record.isComplete {
                    StatusPill(text: "Yarım kaldı", tone: .warning)
                }
            }
            HStack(spacing: 14) {
                Label(Formatters.longDate(record.startedAt), systemImage: "calendar")
                Label(Formatters.time(record.startedAt), systemImage: "clock")
                Label(record.mode.title, systemImage: record.mode.systemImage)
            }
            .font(.callout)
            .foregroundStyle(Color.pkMuted)
        }
    }
}

/// Kayıt → Metne çevirme → Not taslağı adımlarının bu seanstaki durumu.
private struct DetailPipeline: View {
    @ObservedObject var transcription: TranscriptionService
    let saved: SavedSession

    var body: some View {
        let record = saved.record
        PipelineView(steps: [
            record.isComplete
                ? PipelineStep(
                    title: "Kayıt",
                    detail: record.mode == .imported
                        ? "İçe aktarıldı · \(Formatters.duration(record.duration))"
                        : Formatters.duration(record.duration),
                    state: .done
                )
                : PipelineStep(title: "Kayıt", detail: "Yarım kaldı", state: .warning),
            transcriptionStep,
            PipelineStep(title: "Not taslağı", detail: "Yakında", state: .upcoming),
        ])
    }

    private var transcriptionStep: PipelineStep {
        if let transcript = transcription.transcript(for: saved) {
            return PipelineStep(title: "Metne çevirme", detail: "\(transcript.lines.count) bölüm, bu Mac'te", state: .done)
        }
        if let job = transcription.jobs[saved.id] {
            if case .failed = job.phase {
                return PipelineStep(title: "Metne çevirme", detail: "Tamamlanamadı", state: .warning)
            }
            return PipelineStep(title: "Metne çevirme", detail: job.phase.title, state: .active)
        }
        return PipelineStep(title: "Metne çevirme", detail: "Henüz çevrilmedi", state: .upcoming)
    }
}
