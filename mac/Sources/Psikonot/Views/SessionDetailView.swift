import SwiftUI

/// Kaydedilmiş bir seans: tek bir belge. Üstte başlık ve ses ekleri, altında psikoloğun
/// notları, metin dökümü ve (yakında) not taslağı.
struct SessionDetailView: View {
    @EnvironmentObject private var session: SessionController
    let saved: SavedSession

    /// Görünüm kimliği seansa bağlı (`.id(id)`), bu yüzden oynatıcı seans başına bir kez oluşur.
    /// Gözlenmez: her saniyedeki konum değişimi yalnızca şerit ve dökümü yeniden çizer.
    @State private var player: SessionPlayer
    @State private var notes: String
    @State private var confirmTrash = false

    init(saved: SavedSession) {
        self.saved = saved
        _notes = State(initialValue: saved.record.therapistNotes ?? "")
        _player = State(initialValue: SessionPlayer(tracks: Self.tracks(for: saved)))
    }

    private static func tracks(for saved: SavedSession) -> [SessionPlayer.Track] {
        switch saved.record.mode {
        case .online:
            return [
                .init(url: saved.microphoneURL, offset: 0),
                .init(url: saved.clientURL, offset: saved.record.clientChannelOffset ?? 0),
            ]
        case .inPerson:
            return [.init(url: saved.microphoneURL, offset: 0)]
        case .imported:
            return [.init(url: saved.primaryAudioURL, offset: 0)]
        }
    }

    private var record: SessionRecord { saved.record }

    var body: some View {
        DocumentPage {
            ScrollViewReader { scroller in
            VStack(alignment: .leading, spacing: 0) {
            DocumentHeader(dateLine: Formatters.documentDate(record.startedAt), monogram: record.title) {
                Text(record.title)
                    .font(.pkDocTitle)
                    .foregroundStyle(Color.pkInk)
                    .textSelection(.enabled)
            } properties: {
                PropertyChip(text: record.mode.title, systemImage: record.mode.systemImage)
                if record.isComplete {
                    PropertyChip(text: Formatters.duration(record.duration), systemImage: "clock")
                } else {
                    PropertyChip(text: "Yarım kaldı", systemImage: "exclamationmark.triangle", tint: .pkWarning)
                }
                if let source = record.clientAudioSource {
                    PropertyChip(text: source, systemImage: "speaker.wave.2")
                }
                if let client = session.client(for: saved) {
                    Button {
                        session.sidebarMode = .clients
                        session.selection = .client(client.id)
                    } label: {
                        PropertyChip(text: client.trimmedLabel ?? "Danışan sayfası", systemImage: "person.crop.circle", tint: .pkAccent)
                    }
                    .buttonStyle(.plain)
                    .help("\(client.code) danışan sayfasını aç")
                }
                TranscriptChip(transcription: session.transcription, saved: saved)
            }
            .pkAppear()

            SessionTimeline(
                player: player,
                transcript: session.transcription.transcript(for: saved),
                fallbackDuration: record.duration
            ) { time in
                scroll(scroller, to: time)
            }
            .padding(.bottom, record.isComplete && record.stoppedAtLimit != true ? 36 : 8)
            .pkAppear(delay: 0.04)

            if record.stoppedAtLimit == true {
                Text("Kayıt 3 saat sınırında kendiliğinden durduruldu.")
                    .font(.pkMeta)
                    .foregroundStyle(Color.pkWarning)
                    .padding(.bottom, 28)
            }

            if !record.isComplete {
                Text("Seans düzgün kapanmadığı için ses dosyası okunamayabilir.")
                    .font(.pkMeta)
                    .foregroundStyle(Color.pkWarning)
                    .padding(.bottom, 28)
            }

            DocSection("Notlarım") {
                DocumentEditor(text: $notes, placeholder: "Bu seansla ilgili not ekleyin…", minHeight: 60)
                    .accessibilityLabel("Seans notlarınız")
                    .onChange(of: notes) { _, newValue in
                        session.updateNotes(newValue, for: saved.id)
                    }
            }
            .pkAppear(delay: 0.08)

            TranscriptSection(transcription: session.transcription, saved: saved, player: player)
                .pkAppear(delay: 0.12)

            NoteDraftPlaceholder()
                .pkAppear(delay: 0.16)
            }
            }
        }
        .navigationTitle("")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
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
                player.stop()
                session.moveToTrash(saved)
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("\(Formatters.shortDate(record.startedAt)) \(Formatters.time(record.startedAt)) tarihli seansın ses dosyaları ve notları Çöp Kutusu'na taşınır. Çöp Kutusu boşaltılana kadar geri alabilirsiniz.")
        }
        .onDisappear { player.stop() }
    }

    /// Şeritte tıklanan andaki konuşma sırasını ekrana getir.
    private func scroll(_ scroller: ScrollViewProxy, to time: Double) {
        guard let turns = session.transcription.transcript(for: saved)?.turns(),
              let turn = turns.last(where: { $0.start <= time + 0.5 }) ?? turns.first else { return }
        pkWithAnimation(.pkSpring) {
            scroller.scrollTo(turn.anchorID, anchor: UnitPoint(x: 0, y: 0.3))
        }
    }
}

/// Başlığın altındaki döküm durumu etiketi.
private struct TranscriptChip: View {
    @ObservedObject var transcription: TranscriptionService
    let saved: SavedSession

    private enum Status { case none, working, failed, ready }

    private var status: Status {
        if transcription.transcript(for: saved) != nil { return .ready }
        guard let job = transcription.jobs[saved.id] else { return .none }
        if case .failed = job.phase { return .failed }
        return .working
    }

    var body: some View {
        // Durum değişince etiket küçülerek gider, yenisi büyüyerek gelir.
        ZStack {
            switch status {
            case .ready:
                PropertyChip(text: "Döküm hazır", systemImage: "checkmark", tint: .pkAccent)
                    .transition(.pkPop)
            case .failed:
                PropertyChip(text: "Çevrilemedi", systemImage: "exclamationmark.circle", tint: .pkDanger)
                    .transition(.pkPop)
            case .working:
                PropertyChip(text: "Çevriliyor", systemImage: "text.bubble", tint: .pkAccent)
                    .symbolEffect(.pulse, options: .repeating)
                    .transition(.pkPop)
            case .none:
                EmptyView()
            }
        }
        .pkAnimation(.pkSpring, value: status)
    }
}

/// Not taslağı henüz yok. Yerini ve başlıklarını şimdiden gösterir.
private struct NoteDraftPlaceholder: View {
    /// docs/proje-dosyasi.md, bölüm 3.
    private static let sections = [
        "Danışanın getirdiği konu",
        "Gözlemler",
        "Uygulanan teknikler",
        "Verilen ev ödevi",
        "Risk notu (varsa)",
        "Bir sonraki seansın planı",
    ]

    var body: some View {
        DocSection("Not taslağı", trailing: {
            Text("Yakında")
                .foregroundStyle(Color.pkFaint)
        }) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Taslak, metin dökümünden bu başlıklarla hazırlanacak. Siz kontrol edip onaylamadan hiçbir yere kaydedilmeyecek.")
                    .font(.pkBody)
                    .foregroundStyle(Color.pkMuted)
                    .lineSpacing(pkBodyLineSpacing)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Self.sections, id: \.self) { title in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(Color.pkLine)
                                .frame(width: 5, height: 5)
                            Text(title)
                                .font(.pkBody)
                                .foregroundStyle(Color.pkFaint)
                        }
                    }
                }
                Text("Psikonot teşhis koymaz, tedavi önermez; yalnızca seansta konuşulanları belgeler.")
                    .font(.pkMeta)
                    .foregroundStyle(Color.pkFaint)
            }
        }
    }
}
