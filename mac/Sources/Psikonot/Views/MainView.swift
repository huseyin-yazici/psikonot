import SwiftUI

/// Ana pencere: Notlar'daki gibi solda seans listesi, sağda seçili seansın belgesi.
struct MainView: View {
    @EnvironmentObject private var session: SessionController
    @State private var query = ""

    var body: some View {
        NavigationSplitView {
            Sidebar(query: query)
                .searchable(text: $query, placement: .sidebar,
                            prompt: session.sidebarMode == .sessions ? "Seanslarda ara" : "Danışanlarda ara")
                .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 360)
        } detail: {
            // Seans değişince sayfalar çapraz geçer; sayfanın bölümleri de (`pkAppear`)
            // sırayla hafifçe yükselir.
            ZStack {
                detail
                    .transition(.opacity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.pkPaper)
            .pkAnimation(.pkSpring, value: DetailKey(selection: session.selection, isRecording: session.isRecording))
        }
        .tint(.pkAccentFill)
        .frame(minWidth: 860, minHeight: 580)
        .audioImport(session)
        .sheet(isPresented: $session.isNewClientPresented) {
            NewClientSheet()
                .environmentObject(session)
        }
        .onAppear { session.refresh() }
    }

    private struct DetailKey: Equatable {
        let selection: SidebarItem?
        let isRecording: Bool
    }

    @ViewBuilder
    private var detail: some View {
        if let active = session.active, session.selection == .live || session.selection == .newSession {
            LiveSessionView(active: active)
                .id("live")
        } else if case let .session(id)? = session.selection, let saved = session.session(id) {
            SessionDetailView(saved: saved)
                .id(id)
        } else if case let .client(id)? = session.selection, let client = session.client(id) {
            ClientDetailView(client: client)
                .id(id)
        } else {
            NewSessionView()
                .id("new")
        }
    }
}

// MARK: - Kenar çubuğu

private struct Sidebar: View {
    @EnvironmentObject private var session: SessionController
    let query: String

    private struct RowsKey: Equatable {
        let isRecording: Bool
        let isDrafting: Bool
        let ids: [UUID]
    }

    private var filtered: [SavedSession] {
        let needle = query.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return session.sessions }
        return session.sessions.filter { saved in
            let record = saved.record
            var haystack = [record.title, record.therapistNotes ?? "", record.mode.title,
                            session.client(for: saved)?.label ?? ""]
            if let transcript = session.transcription.transcript(for: saved) {
                haystack.append(transcript.lines.map(\.text).joined(separator: " "))
            }
            return haystack.contains { $0.localizedStandardContains(needle) }
        }
    }

    var body: some View {
        // Alt bilgi listenin altında ayrı durur; liste uzayınca satırların üstüne binmez.
        VStack(spacing: 0) {
        SidebarHeader()
        Picker("Liste", selection: $session.sidebarMode) {
            ForEach(SidebarMode.allCases) { mode in
                Text(mode.title).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        List(selection: $session.selection) {
            if session.sidebarMode == .clients {
                ClientSidebarSection(query: query)
            } else {
            if !session.isRecording, query.isEmpty {
                CalendarSection(calendar: session.calendar)
            }

            if let active = session.active {
                Section {
                    LiveSidebarRow(active: active)
                        .tag(SidebarItem.live)
                }
            } else if session.selection == .newSession {
                Section {
                    DraftSidebarRow(code: session.clientCode, event: session.preparedEvent)
                        .tag(SidebarItem.newSession)
                }
            }

            if session.sessions.isEmpty {
                EmptySidebar()
                    .selectionDisabled()
            } else if filtered.isEmpty {
                Text("“\(query)” için sonuç yok")
                    .font(.pkMeta)
                    .foregroundStyle(Color.pkMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)
                    .selectionDisabled()
            } else {
                ForEach(SessionGroup.make(from: filtered)) { group in
                    Section(group.title) {
                        ForEach(group.sessions) { saved in
                            SessionSidebarRow(saved: saved, transcription: session.transcription)
                                .tag(SidebarItem.session(saved.id))
                        }
                    }
                }
            }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        // Canlı seans ve taslak satırı, yeni ya da silinen seanslar kayarak gelir/gider.
        .pkAnimation(.pkSpring, value: RowsKey(
            isRecording: session.isRecording,
            isDrafting: session.selection == .newSession,
            ids: filtered.map(\.id)
        ))
        .pkAnimation(.pkFade, value: session.sidebarMode)
            PrivacyFooter()
        }
        .pkSidebarSurface()
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    session.isImporterPresented = true
                } label: {
                    Label("Ses dosyası içe aktar", systemImage: "square.and.arrow.down")
                }
                .help("Ses ya da video kaydı (ör. Zoom .mp4) içe aktar. Dosyayı pencereye sürükleyip bırakabilirsiniz de.")
                .disabled(session.isRecording)

                Button {
                    session.sidebarMode = .sessions
                    session.selection = session.isRecording ? .live : .newSession
                } label: {
                    Label("Yeni seans", systemImage: "square.and.pencil")
                }
                .help("Yeni seans (⌘N)")
                .keyboardShortcut("n")
            }
        }
    }
}

/// Bugünün takvimdeki sıradaki seansları. Takvim kapalıysa görünmez.
private struct CalendarSection: View {
    @ObservedObject var calendar: CalendarService

    var body: some View {
        if calendar.isEnabled, !calendar.upcoming.isEmpty {
            Section("Takvim") {
                ForEach(calendar.upcoming.prefix(3)) { event in
                    CalendarSidebarRow(event: event)
                        .selectionDisabled()
                }
            }
        }
    }
}

/// Satır düzeni Notlar'daki gibi: kalın başlık; altında saat ve önizleme; en altta tür.
private struct SidebarRowLayout<Accessory: View>: View {
    let title: String
    var monogram: String?
    var isLive = false
    let date: String
    var dateTint: Color = .pkInk
    let preview: String
    let footnote: String
    let footnoteImage: String
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                Monogram(title: monogram ?? title, size: 28)
                if isLive {
                    Circle()
                        .strokeBorder(Color.pkDanger, lineWidth: 2)
                        .frame(width: 34, height: 34)
                }
            }
            .frame(width: 34, height: 34)
            .padding(.top, 1)
            text
        }
        .padding(.vertical, 5)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.pkInk)
                    .lineLimit(1)
                Spacer(minLength: 4)
                accessory()
            }
            HStack(spacing: 6) {
                Text(date)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(dateTint)
                    .monospacedDigit()
                Text(preview)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.pkMuted)
                    .lineLimit(1)
            }
            Label(footnote, systemImage: footnoteImage)
                .labelStyle(SmallIconLabelStyle())
                .font(.system(size: 11))
                .foregroundStyle(Color.pkFaint)
                .lineLimit(1)
        }
    }
}

struct SmallIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.font(.system(size: 9, weight: .semibold))
            configuration.title
        }
    }
}

private struct LiveSidebarRow: View {
    let active: SessionController.ActiveSession

    var body: some View {
        SidebarRowLayout(
            title: active.record.title,
            isLive: true,
            date: "Kayıtta",
            dateTint: .pkDanger,
            preview: "\(active.record.mode.title) seans sürüyor",
            footnote: "\(Formatters.time(active.record.startedAt))'de başladı",
            footnoteImage: "record.circle"
        ) {
            HStack(spacing: 5) {
                RecordingDot(size: 7)
                ElapsedTime(since: active.record.startedAt)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.pkDanger)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Kayıt sürüyor: \(active.record.title)")
    }
}

private struct DraftSidebarRow: View {
    let code: String
    let event: CalendarEvent?

    var body: some View {
        SidebarRowLayout(
            title: code.isBlank ? "Yeni seans" : code,
            date: Formatters.time(event?.start ?? Date()),
            preview: event.map { "Takvimden · \($0.placeTitle)" } ?? "Başlamaya hazır",
            footnote: "Taslak",
            footnoteImage: "square.and.pencil"
        ) { EmptyView() }
    }
}

private struct SessionSidebarRow: View {
    let saved: SavedSession
    @ObservedObject var transcription: TranscriptionService

    private var record: SessionRecord { saved.record }

    private var isTranscribing: Bool {
        guard let job = transcription.jobs[record.id] else { return false }
        if case .failed = job.phase { return false }
        return true
    }

    /// Önizleme satırı: önce psikoloğun notu, yoksa dökümün ilk cümlesi.
    private var preview: String {
        if let notes = record.therapistNotes, !notes.isBlank {
            return notes.split(whereSeparator: \.isNewline).first.map(String.init) ?? notes
        }
        if let line = transcription.transcript(for: saved)?.lines.first {
            return line.text
        }
        if isTranscribing { return "Metne çevriliyor…" }
        return record.isComplete ? "Not yok" : "Kayıt düzgün kapanmadı"
    }

    var body: some View {
        SidebarRowLayout(
            title: record.title,
            date: Formatters.listDate(record.startedAt),
            preview: preview,
            footnote: record.isComplete
                ? "\(record.mode.title) · \(Formatters.duration(record.duration))"
                : record.mode.title,
            footnoteImage: record.mode.systemImage
        ) {
            if isTranscribing {
                ProgressView()
                    .controlSize(.mini)
                    .help("Metne çevriliyor")
                    .transition(.pkPop)
            } else if !record.isComplete {
                StatusPill(text: "Yarım", tone: .warning)
            }
        }
        .pkAnimation(.pkFade, value: isTranscribing)
    }
}

/// Kenar çubuğunun üstü: marka adı ve bugünün tarihi.
private struct SidebarHeader: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Psikonot")
                .font(.system(size: 20, weight: .semibold, design: .serif))
                .foregroundStyle(Color.pkInk)
            Spacer()
            Text(Date.now.formatted(.dateTime.day().month(.wide).weekday(.abbreviated).locale(Formatters.locale)))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.pkMuted)
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
    }
}

private struct EmptySidebar: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "waveform")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(Color.pkFaint)
            Text("Henüz seans yok")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.pkMuted)
            Text("Kaydettiğiniz seanslar burada listelenir.")
                .font(.pkMeta)
                .foregroundStyle(Color.pkFaint)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }
}

private struct PrivacyFooter: View {
    @EnvironmentObject private var session: SessionController

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock.fill")
                .font(.system(size: 10))
            Text("Kayıtlar yalnızca bu Mac'te")
                .font(.system(size: 11))
            Spacer()
            Button {
                session.openRecordingsFolder()
            } label: {
                Image(systemName: "folder")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            .help("Kayıt klasörünü Finder'da aç")
            .accessibilityLabel("Kayıt klasörünü aç")
        }
        .foregroundStyle(Color.pkMuted)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

struct SessionGroup: Identifiable {
    let title: String
    let sessions: [SavedSession]

    var id: String { title }

    static func make(from sessions: [SavedSession], now: Date = Date()) -> [SessionGroup] {
        var order: [String] = []
        var grouped: [String: [SavedSession]] = [:]
        for saved in sessions {
            let title = groupTitle(for: saved.record.startedAt, now: now)
            if grouped[title] == nil { order.append(title) }
            grouped[title, default: []].append(saved)
        }
        return order.map { SessionGroup(title: $0, sessions: grouped[$0] ?? []) }
    }

    private static func groupTitle(for date: Date, now: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Bugün" }
        if calendar.isDateInYesterday(date) { return "Dün" }
        if let days = calendar.dateComponents([.day], from: date, to: now).day, days < 7 { return "Önceki 7 gün" }
        return date.formatted(.dateTime.month(.wide).year().locale(Formatters.locale)).capitalized(with: Formatters.locale)
    }
}
