import SwiftUI

// MARK: - Kenar çubuğu

/// Kenar çubuğundaki danışan listesi: son görüşülen başta.
struct ClientSidebarSection: View {
    @EnvironmentObject private var session: SessionController
    let query: String

    private var sorted: [Client] {
        let needle = query.trimmingCharacters(in: .whitespaces)
        let matching = needle.isEmpty ? session.clients : session.clients.filter {
            $0.code.localizedStandardContains(needle) || ($0.label ?? "").localizedStandardContains(needle)
        }
        return matching.sorted { lhs, rhs in
            let left = session.sessions(of: lhs).first?.record.startedAt ?? lhs.createdAt
            let right = session.sessions(of: rhs).first?.record.startedAt ?? rhs.createdAt
            return left > right
        }
    }

    var body: some View {
        Section {
            Button {
                session.isNewClientPresented = true
            } label: {
                Label("Yeni danışan", systemImage: "plus")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.pkInk)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 4)
            .selectionDisabled()
        }

        if session.clients.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "person.2")
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(Color.pkFaint)
                Text("Henüz danışan yok")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.pkMuted)
                Text("Seans başlatırken yazdığınız kodlar burada listelenir.")
                    .font(.pkMeta)
                    .foregroundStyle(Color.pkFaint)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 32)
            .selectionDisabled()
        } else if sorted.isEmpty {
            Text("“\(query)” için sonuç yok")
                .font(.pkMeta)
                .foregroundStyle(Color.pkMuted)
                .frame(maxWidth: .infinity)
                .padding(.top, 24)
                .selectionDisabled()
        } else {
            Section("Danışanlar") {
                ForEach(sorted) { client in
                    ClientSidebarRow(client: client, sessions: session.sessions(of: client))
                        .tag(SidebarItem.client(client.id))
                }
            }
        }
    }
}

private struct ClientSidebarRow: View {
    let client: Client
    let sessions: [SavedSession]

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Monogram(title: client.code, size: 28)
                .frame(width: 34, height: 34)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(client.code)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.pkInk)
                        .lineLimit(1)
                    if let label = client.trimmedLabel {
                        Text(label)
                            .font(.system(size: 12))
                            .foregroundStyle(Color.pkMuted)
                            .lineLimit(1)
                    }
                }
                Text(summary)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.pkFaint)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }

    private var summary: String {
        guard let last = sessions.first else { return "Henüz seans yok" }
        return "\(sessions.count) seans · son: \(Formatters.listDate(last.record.startedAt))"
    }
}

// MARK: - Danışan sayfası

/// Danışanın sayfası: bilgileri, varsayılan seans ayarları, genel notlar ve seansları.
struct ClientDetailView: View {
    @EnvironmentObject private var session: SessionController
    @State private var draft: Client
    @State private var codeDraft: String
    @State private var codeError: String?
    @State private var confirmDelete = false
    @FocusState private var codeFocused: Bool

    init(client: Client) {
        _draft = State(initialValue: client)
        _codeDraft = State(initialValue: client.code)
    }

    private var sessions: [SavedSession] {
        session.clients.first { $0.id == draft.id }.map(session.sessions(of:)) ?? []
    }

    var body: some View {
        DocumentPage {
            DocumentHeader(dateLine: dateLine, monogram: draft.code) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(draft.code)
                        .font(.pkDocTitle)
                        .foregroundStyle(Color.pkInk)
                        .textSelection(.enabled)
                    if let label = draft.trimmedLabel {
                        Text(label)
                            .font(.pkBody)
                            .foregroundStyle(Color.pkMuted)
                    }
                }
            } properties: {
                PropertyChip(text: sessions.isEmpty ? "Henüz seans yok" : "\(sessions.count) seans", systemImage: "list.bullet")
                if let last = sessions.first {
                    PropertyChip(text: "Son seans \(Formatters.shortDate(last.record.startedAt))", systemImage: "clock")
                }
                if let date = draft.consentFormDate {
                    PropertyChip(text: "Rıza formu \(Formatters.shortDate(date))", systemImage: "checkmark.shield", tint: .pkAccent)
                } else {
                    PropertyChip(text: "Rıza formu yok", systemImage: "exclamationmark.shield", tint: .pkWarning)
                }
            }
            .pkAppear()

            Button {
                if let client = session.client(draft.id) { session.prepareSession(for: client) }
            } label: {
                Label("Bu danışanla seans başlat", systemImage: "record.circle")
                    .padding(.horizontal, 6)
            }
            .pkProminentButtonStyle()
            .controlSize(.large)
            .disabled(session.isRecording)
            .help(session.isRecording ? "Önce süren seansı bitirin." : "Yeni seans bu danışanın son ayarlarıyla hazırlanır.")
            .padding(.bottom, 32)
            .pkAppear(delay: 0.03)

            DocSection("Bilgiler") {
                VStack(spacing: 0) {
                    ClientField(title: "Kod", systemImage: "number") {
                        VStack(alignment: .leading, spacing: 3) {
                            TextField("Kod", text: $codeDraft)
                                .textFieldStyle(.roundedBorder)
                                .frame(maxWidth: 180)
                                .focused($codeFocused)
                                .onSubmit(commitCode)
                            if let codeError {
                                Text(codeError)
                                    .font(.pkMeta)
                                    .foregroundStyle(Color.pkDanger)
                            }
                        }
                    }
                    ClientField(title: "İsim etiketi", systemImage: "person.text.rectangle") {
                        VStack(alignment: .leading, spacing: 3) {
                            TextField("İsim etiketi", text: labelBinding, prompt: Text("İsteğe bağlı"))
                                .textFieldStyle(.roundedBorder)
                                .frame(maxWidth: 260)
                            Text("Yalnızca bu Mac'te, ana pencerede görünür. Kayıt ekranında, bildirimlerde ve seans dosyalarında yer almaz.")
                                .font(.pkMeta)
                                .foregroundStyle(Color.pkFaint)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    ClientField(title: "Seans türü", systemImage: "rectangle.on.rectangle") {
                        Picker("Seans türü", selection: modeBinding) {
                            ForEach(SessionMode.recordable) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    }
                    ClientField(title: "Süre", systemImage: "clock") {
                        durationPicker(minutes: minutesBinding)
                    }
                    if modeBinding.wrappedValue == .inPerson {
                        ClientField(title: "Konuşan kişi", systemImage: "person.2") {
                            SpeakerCountPicker(count: speakersBinding)
                        }
                    }
                    ClientField(title: "Rıza formu", systemImage: "checkmark.shield") {
                        HStack(spacing: 12) {
                            Toggle("Yazılı rıza formu alındı", isOn: consentBinding)
                                .toggleStyle(.checkbox)
                            if draft.consentFormDate != nil {
                                DatePicker("Tarih", selection: consentDateBinding, displayedComponents: .date)
                                    .labelsHidden()
                                    .environment(\.locale, Formatters.locale)
                                    .fixedSize()
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.pkFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Text("Seans türü, süre ve kişi sayısı her seansta son kullanılan ayarlarla güncellenir.")
                    .font(.pkMeta)
                    .foregroundStyle(Color.pkMuted)
            }
            .pkAnimation(.pkSpring, value: modeBinding.wrappedValue)
            .pkAppear(delay: 0.06)

            DocSection("Genel notlar") {
                DocumentEditor(
                    text: notesBinding,
                    placeholder: "Danışanla ilgili kalıcı notlar: başvuru nedeni, hedefler, dikkat edilecekler…",
                    minHeight: 60
                )
                .accessibilityLabel("Danışan hakkında genel notlar")
            }
            .pkAppear(delay: 0.09)

            DocSection("Seanslar") {
                if sessions.isEmpty {
                    Text("Bu danışanla henüz seans kaydedilmedi.")
                        .font(.pkBody)
                        .foregroundStyle(Color.pkMuted)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(sessions.enumerated()), id: \.element.id) { index, saved in
                            ClientSessionRow(saved: saved, number: sessions.count - index) {
                                session.sidebarMode = .sessions
                                session.selection = .session(saved.id)
                            }
                            if index < sessions.count - 1 { Divider() }
                        }
                    }
                }
            }
            .pkAppear(delay: 0.12)
        }
        .navigationTitle("")
        .onChange(of: codeFocused) { _, focused in
            if !focused { commitCode() }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("Danışanı kaldır", systemImage: "person.crop.circle.badge.minus")
                }
                .help("Danışanı listeden kaldır")
            }
        }
        .confirmationDialog("\(draft.code) danışan listesinden kaldırılsın mı?", isPresented: $confirmDelete) {
            Button("Listeden kaldır", role: .destructive) {
                if let client = session.client(draft.id) { session.deleteClient(client) }
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Seansları silinmez; kenar çubuğundaki seans listesinde kalır. İsim etiketi ve genel notlar silinir.")
        }
    }

    private var dateLine: String {
        "Danışan · Eklendi: \(draft.createdAt.formatted(.dateTime.day().month(.wide).year().locale(Formatters.locale)))"
    }

    private func commitCode() {
        let trimmed = codeDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != draft.code else { codeError = nil; return }
        var updated = draft
        updated.code = trimmed
        if let error = session.updateClient(updated) {
            codeError = error
        } else {
            codeError = nil
            draft.code = trimmed
        }
    }

    /// Kod dışındaki alanlar değiştikçe hemen kaydedilir.
    private func binding<Value>(_ keyPath: WritableKeyPath<Client, Value>) -> Binding<Value> {
        Binding {
            draft[keyPath: keyPath]
        } set: { newValue in
            draft[keyPath: keyPath] = newValue
            var saved = session.client(draft.id) ?? draft
            saved[keyPath: keyPath] = newValue
            session.updateClient(saved)
        }
    }

    private var labelBinding: Binding<String> {
        Binding { draft.label ?? "" } set: { binding(\.label).wrappedValue = $0 }
    }

    private var notesBinding: Binding<String> {
        Binding { draft.notes ?? "" } set: { binding(\.notes).wrappedValue = $0.isBlank ? nil : $0 }
    }

    private var modeBinding: Binding<SessionMode> {
        Binding { draft.defaultMode ?? .online } set: { binding(\.defaultMode).wrappedValue = $0 }
    }

    private var minutesBinding: Binding<Int> {
        Binding { draft.defaultMinutes ?? SessionController.defaultPlannedMinutes } set: { binding(\.defaultMinutes).wrappedValue = $0 }
    }

    private var speakersBinding: Binding<Int> {
        Binding { draft.defaultSpeakerCount ?? 2 } set: { binding(\.defaultSpeakerCount).wrappedValue = $0 }
    }

    private var consentBinding: Binding<Bool> {
        Binding { draft.consentFormDate != nil } set: { binding(\.consentFormDate).wrappedValue = $0 ? Date() : nil }
    }

    private var consentDateBinding: Binding<Date> {
        Binding { draft.consentFormDate ?? Date() } set: { binding(\.consentFormDate).wrappedValue = $0 }
    }
}

/// Danışan sayfasındaki "Kod ……… [AY-03]" satırı.
private struct ClientField<Value: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder let value: () -> Value

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Label(title, systemImage: systemImage)
                .font(.pkBody)
                .foregroundStyle(Color.pkMuted)
                .frame(width: 150, alignment: .leading)
            value()
                .font(.pkBody)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 7)
    }
}

private struct ClientSessionRow: View {
    let saved: SavedSession
    let number: Int
    let open: () -> Void

    private var record: SessionRecord { saved.record }

    var body: some View {
        Button(action: open) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(number).")
                    .font(.pkMeta.weight(.semibold))
                    .foregroundStyle(Color.pkFaint)
                    .monospacedDigit()
                    .frame(width: 28, alignment: .trailing)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Formatters.documentDate(record.startedAt))
                        .font(.pkBody)
                        .foregroundStyle(Color.pkInk)
                    Text(preview)
                        .font(.pkMeta)
                        .foregroundStyle(Color.pkMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(record.isComplete ? "\(record.mode.title) · \(Formatters.duration(record.duration))" : "Yarım kaldı")
                    .font(.pkMeta)
                    .foregroundStyle(record.isComplete ? Color.pkMuted : Color.pkWarning)
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.pkFaint)
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var preview: String {
        if let notes = record.therapistNotes, !notes.isBlank {
            return notes.split(whereSeparator: \.isNewline).first.map(String.init) ?? notes
        }
        return "Not yok"
    }
}

// MARK: - Yeni danışan

struct NewClientSheet: View {
    @EnvironmentObject private var session: SessionController
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var label = ""
    @State private var mode: SessionMode = .online

    private var duplicate: Client? { session.client(matchingCode: code) }
    private var canAdd: Bool { !Client.normalized(code).isEmpty && duplicate == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Yeni danışan")
                .font(.pkWindowTitle)
                .foregroundStyle(Color.pkInk)
                .padding(.bottom, 16)

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 14) {
                GridRow {
                    Text("Kod")
                        .foregroundStyle(Color.pkMuted)
                        .gridColumnAlignment(.trailing)
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Kod", text: $code, prompt: Text("ör. AY-03"))
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 200)
                        Text(duplicate.map { "“\($0.code)” zaten listede." } ?? "Seans dosyalarında ve kayıt ekranında bu görünür.")
                            .font(.pkMeta)
                            .foregroundStyle(duplicate == nil ? Color.pkFaint : Color.pkDanger)
                    }
                }
                GridRow {
                    Text("İsim etiketi")
                        .foregroundStyle(Color.pkMuted)
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("İsim etiketi", text: $label, prompt: Text("İsteğe bağlı"))
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 260)
                        Text("Yalnızca bu Mac'te, ana pencerede görünür.")
                            .font(.pkMeta)
                            .foregroundStyle(Color.pkFaint)
                    }
                }
                GridRow {
                    Text("Seans türü")
                        .foregroundStyle(Color.pkMuted)
                    Picker("Seans türü", selection: $mode) {
                        ForEach(SessionMode.recordable) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
            .font(.system(size: 13))
            .padding(.bottom, 24)

            HStack {
                Spacer()
                Button("Vazgeç", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .controlSize(.large)
                Button("Danışanı ekle") {
                    if var client = session.addClient(code: code, label: label) {
                        client.defaultMode = mode
                        session.updateClient(client)
                        session.sidebarMode = .clients
                        session.selection = .client(client.id)
                    }
                    dismiss()
                }
                .pkProminentButtonStyle()
                .controlSize(.large)
                .disabled(!canAdd)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
        .background(Color.pkPaper)
        .tint(.pkAccentFill)
    }
}

// MARK: - Danışan seçme

/// Kod alanının yanındaki menü: listeden danışan seçer (kodu alana yazar).
struct ClientPickerMenu: View {
    @EnvironmentObject private var session: SessionController
    @Binding var code: String

    var body: some View {
        Menu {
            if session.clients.isEmpty {
                Text("Henüz danışan yok")
            }
            ForEach(recent) { client in
                Button {
                    code = client.code
                } label: {
                    if let label = client.trimmedLabel {
                        Text("\(client.code) · \(label)")
                    } else {
                        Text(client.code)
                    }
                }
            }
            if !code.isBlank {
                Divider()
                Button("Danışansız seans") { code = "" }
            }
        } label: {
            Image(systemName: "person.crop.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .fixedSize()
        .help("Danışan listesinden seç")
        .accessibilityLabel("Danışan seç")
    }

    private var recent: [Client] {
        session.clients.sorted { lhs, rhs in
            let left = session.sessions(of: lhs).first?.record.startedAt ?? lhs.createdAt
            let right = session.sessions(of: rhs).first?.record.startedAt ?? rhs.createdAt
            return left > right
        }
    }
}

// MARK: - Canlı seans

/// Kayıt sırasında: bu kaçıncı seans ve geçen seansın notu. İsim etiketi gösterilmez;
/// psikolog ekran paylaşırsa karşı taraf görmesin.
struct LiveClientCard: View {
    let number: Int
    let previous: SavedSession?
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.pkAccent)
                Text(headline)
                    .font(.pkMeta.weight(.semibold))
                    .foregroundStyle(Color.pkInk)
                    .monospacedDigit()
            }
            if let previous {
                if let notes = previous.record.therapistNotes, !notes.isBlank {
                    Text(notes)
                        .font(.pkBody)
                        .foregroundStyle(Color.pkMuted)
                        .lineSpacing(pkBodyLineSpacing)
                        .lineLimit(expanded ? nil : 3)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                    if notes.count > 180 || notes.split(whereSeparator: \.isNewline).count > 3 {
                        Button(expanded ? "Daha az göster" : "Tümünü göster") {
                            pkWithAnimation(.pkSpring) { expanded.toggle() }
                        }
                        .buttonStyle(.textLink)
                        .font(.pkMeta)
                    }
                } else {
                    Text("Geçen seansta not alınmamış.")
                        .font(.pkMeta)
                        .foregroundStyle(Color.pkFaint)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.pkFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var headline: String {
        guard let previous else { return "İlk seans" }
        let date = previous.record.startedAt
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: date),
                                                   to: Calendar.current.startOfDay(for: Date())).day ?? 0
        let ago: String
        switch days {
        case 0: ago = "bugün"
        case 1: ago = "dün"
        default: ago = "\(days) gün önce"
        }
        return "\(number). seans · Geçen seans \(Formatters.shortDate(date)), \(ago)"
    }
}
