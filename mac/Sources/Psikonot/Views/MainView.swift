import SwiftUI

/// Ana pencere: solda seanslar, sağda seçili ekran.
struct MainView: View {
    @EnvironmentObject private var session: SessionController

    var body: some View {
        NavigationSplitView {
            Sidebar()
                .navigationSplitViewColumnWidth(min: 220, ideal: 248, max: 320)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.pkPaper)
        }
        .tint(.pkAccent)
        .frame(minWidth: 820, minHeight: 580)
        .audioImport(session)
        .onAppear { session.refresh() }
    }

    @ViewBuilder
    private var detail: some View {
        if let active = session.active, session.selection == .live || session.selection == .newSession {
            LiveSessionView(active: active)
        } else if case let .session(id)? = session.selection, let saved = session.session(id) {
            SessionDetailView(saved: saved)
                .id(id)
        } else {
            NewSessionView()
        }
    }
}

// MARK: - Kenar çubuğu

private struct Sidebar: View {
    @EnvironmentObject private var session: SessionController

    var body: some View {
        List(selection: $session.selection) {
            Section {
                if let active = session.active {
                    LiveSidebarRow(active: active)
                        .tag(SidebarItem.live)
                } else {
                    Label("Yeni seans", systemImage: "plus.circle.fill")
                        .font(.body.weight(.medium))
                        .tag(SidebarItem.newSession)
                    Button {
                        session.isImporterPresented = true
                    } label: {
                        Label("Ses dosyası içe aktar", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.plain)
                    .selectionDisabled()
                    .help("Başka bir yerde kaydettiğiniz seansı ekleyin. Dosyayı pencereye sürükleyip bırakabilirsiniz de.")
                }
            }

            if session.sessions.isEmpty {
                Section("Seanslar") {
                    Text("İlk seansınızı kaydettiğinizde burada listelenir.")
                        .font(.caption)
                        .foregroundStyle(Color.pkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .selectionDisabled()
                }
            } else {
                ForEach(SessionGroup.make(from: session.sessions)) { group in
                    Section(group.title) {
                        ForEach(group.sessions) { saved in
                            SessionSidebarRow(record: saved.record, transcription: session.transcription)
                                .tag(SidebarItem.session(saved.id))
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PrivacyFooter()
        }
    }
}

private struct LiveSidebarRow: View {
    let active: SessionController.ActiveSession

    var body: some View {
        HStack(spacing: 8) {
            RecordingDot(size: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(active.record.title)
                    .font(.body.weight(.medium))
                ElapsedTime(since: active.record.startedAt)
                    .font(.caption)
                    .foregroundStyle(Color.pkDanger)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Kayıt sürüyor: \(active.record.title)")
    }
}

private struct SessionSidebarRow: View {
    let record: SessionRecord
    @ObservedObject var transcription: TranscriptionService

    private var isTranscribing: Bool {
        guard let job = transcription.jobs[record.id] else { return false }
        if case .failed = job.phase { return false }
        return true
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: record.mode.systemImage)
                .font(.caption)
                .foregroundStyle(Color.pkMuted)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(record.title)
                    .lineLimit(1)
                Text("\(Formatters.time(record.startedAt)) · \(record.mode.title)")
                    .font(.caption)
                    .foregroundStyle(Color.pkMuted)
            }
            Spacer(minLength: 4)
            if isTranscribing {
                StatusPill(text: "Çevriliyor", tone: .accent)
            } else if record.isComplete {
                Text(Formatters.duration(record.duration))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Color.pkMuted)
            } else {
                StatusPill(text: "Yarım", tone: .warning)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct PrivacyFooter: View {
    @EnvironmentObject private var session: SessionController

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(Color.pkAccent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Kayıtlar yalnızca bu Mac'te")
                        .font(.caption.weight(.semibold))
                    Text("Yedeklere girmez, kimseyle paylaşılmaz.")
                        .font(.caption2)
                        .foregroundStyle(Color.pkMuted)
                    Button("Klasörü aç") { session.openRecordingsFolder() }
                        .buttonStyle(.textLink)
                        .font(.caption2)
                        .padding(.top, 2)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
        }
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
        if let days = calendar.dateComponents([.day], from: date, to: now).day, days < 7 { return "Bu hafta" }
        return date.formatted(.dateTime.month(.wide).year().locale(Formatters.locale)).capitalized(with: Formatters.locale)
    }
}
