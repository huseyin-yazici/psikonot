#if DEBUG
import AppKit
import AVFoundation

/// Geliştirme aracı: gerçek bir seans kaydını uçtan uca otomatik dener.
///
///   open -n --env PSIKONOT_SELFTEST=15 --env PSIKONOT_SELFTEST_REPORT=/tmp/rapor.json build/Psikonot.app
///
/// Online bir deneme seansı başlatır, `say` ile Türkçe bir "danışan" konuşması çalar
/// (bu ses bilgisayar sesi kanalına girer), not yazar, süre dolunca seansı bitirir ve
/// dosyaların süresini ve ses seviyesini bir JSON raporuna yazar. Yalnızca debug derlemesinde vardır.
@MainActor
enum DebugSelfTest {
    private static let clientSpeech = """
        Merhaba. Bu hafta uykularım biraz daha iyiydi ama iş yerinde hâlâ çok gerginim. \
        Geçen seans konuştuğumuz düşünce kaydını iki kez doldurdum, getirdim. \
        Annemle konuştuktan sonra kaygım yine arttı.
        """

    static func runIfRequested(session: SessionController) {
        let environment = ProcessInfo.processInfo.environment
        if let importPath = environment["PSIKONOT_SELFTEST_IMPORT"] {
            runImport(path: importPath, session: session, environment: environment)
            return
        }
        guard let seconds = environment["PSIKONOT_SELFTEST"].flatMap(Double.init) else { return }
        let reportURL = URL(fileURLWithPath: environment["PSIKONOT_SELFTEST_REPORT"] ?? "/tmp/psikonot-selftest.json")

        Task { @MainActor in
            var report: [String: Any] = ["requestedSeconds": seconds]
            session.refresh()
            session.mode = .online
            session.sourceID = SessionController.allSystemAudioID
            session.clientCode = "TEST-01"
            session.consentConfirmed = true
            await session.start()

            guard let active = session.active else {
                report["error"] = session.errorMessage ?? "Seans başlamadı"
                finish(report, to: reportURL)
                return
            }

            let speech = Process()
            speech.executableURL = URL(fileURLWithPath: "/usr/bin/say")
            speech.arguments = ["-v", "Yelda", clientSpeech]
            try? speech.run()

            session.liveNotes = "Otomatik deneme notu: uyku, iş stresi, düşünce kaydı."

            var therapistPeak: Float = 0
            var clientPeak: Float = 0
            let end = Date().addingTimeInterval(seconds)
            // PSIKONOT_GUARD_SCALE ile 3 saat sınırı kısaltıldıysa kayıt erken durabilir.
            while Date() < end, session.isRecording {
                try? await Task.sleep(for: .milliseconds(250))
                therapistPeak = max(therapistPeak, session.levels.therapist.max() ?? 0)
                clientPeak = max(clientPeak, session.levels.client.max() ?? 0)
            }
            let clientHeard = session.levels.clientAudioHeard
            if speech.isRunning { speech.terminate() }
            session.stop()

            let saved = SavedSession(record: active.record, folder: active.folder)
            report["folder"] = active.folder.path
            report["therapistMeterPeak"] = therapistPeak
            report["clientMeterPeak"] = clientPeak
            report["clientAudioHeard"] = clientHeard
            report["therapistFile"] = fileReport(saved.microphoneURL)
            report["clientFile"] = fileReport(saved.clientURL)
            report["microphone"] = session.microphoneName
            report["microphoneAuthorization"] = AVCaptureDevice.authorizationStatus(for: .audio).rawValue
            let stored = session.session(active.record.id)
            report["clientChannelOffset"] = stored?.record.clientChannelOffset ?? NSNull()
            report["plannedEnd"] = stored?.record.plannedEnd.map { ISO8601DateFormatter().string(from: $0) } ?? NSNull()
            report["stoppedAtLimit"] = stored?.record.stoppedAtLimit ?? false
            report["recordedSeconds"] = stored?.record.duration ?? NSNull()

            // PSIKONOT_SELFTEST_TRANSCRIBE=1: seans bitince başlayan çeviriyi de bekle.
            if environment["PSIKONOT_SELFTEST_TRANSCRIBE"] == "1", let stored {
                let transcription = session.transcription
                report["modelStateAtStop"] = "\(transcription.modelState)"
                let waitStart = Date()
                while Date().timeIntervalSince(waitStart) < 20 * 60 {
                    if transcription.transcript(for: stored) != nil { break }
                    if case let .failed(message)? = transcription.jobs[stored.id]?.phase {
                        report["transcriptionError"] = message
                        break
                    }
                    if transcription.jobs[stored.id] == nil, !transcription.modelState.isAvailable {
                        report["transcriptionError"] = "Model yok: \(transcription.modelState)"
                        break
                    }
                    try? await Task.sleep(for: .milliseconds(500))
                }
                report["transcriptionWaitSeconds"] = Date().timeIntervalSince(waitStart)
                if let transcript = transcription.transcript(for: stored) {
                    report["transcriptProcessingSeconds"] = transcript.processingSeconds
                    report["transcript"] = transcript.lines.map {
                        "[\(String(format: "%.1f", $0.start))-\(String(format: "%.1f", $0.end))] \($0.speaker.title): \($0.text)"
                    }
                }
            }
            finish(report, to: reportURL)
        }
    }

    /// PSIKONOT_SELFTEST_IMPORT=/yol/kayit.mp3 [PSIKONOT_SELFTEST_SPEAKERS=2]:
    /// dosyayı içe aktarır, metne çevirip konuşmacıları ayırır, dökümü rapora yazar.
    private static func runImport(path: String, session: SessionController, environment: [String: String]) {
        let reportURL = URL(fileURLWithPath: environment["PSIKONOT_SELFTEST_REPORT"] ?? "/tmp/psikonot-selftest.json")
        let speakers = environment["PSIKONOT_SELFTEST_SPEAKERS"].flatMap(Int.init)
        Task { @MainActor in
            var report: [String: Any] = ["import": path]
            session.refresh()
            let started = Date()
            guard let saved = await session.importAudio(from: URL(fileURLWithPath: path), clientCode: "TEST-IMPORT",
                                                  speakerCount: speakers) else {
                report["error"] = session.errorMessage ?? "İçe aktarılamadı"
                finish(report, to: reportURL)
                return
            }
            let transcription = session.transcription
            report["modelState"] = "\(transcription.modelState)"
            while Date().timeIntervalSince(started) < 20 * 60 {
                if transcription.transcript(for: saved) != nil { break }
                if case let .failed(message)? = transcription.jobs[saved.id]?.phase {
                    report["error"] = message
                    break
                }
                if transcription.jobs[saved.id] == nil, !transcription.modelState.isAvailable {
                    report["error"] = "Model yok: \(transcription.modelState)"
                    break
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
            report["seconds"] = Date().timeIntervalSince(started)
            report["folder"] = saved.folder.path
            report["segments"] = transcription.droppedSegments
            report["recovered"] = transcription.recoveredSegments
            if let transcript = transcription.transcript(for: saved) {
                report["speakers"] = transcript.speakerIndices.map(Transcript.personName)
                report["therapistGuess"] = transcript.therapistSpeakerIndex.map(Transcript.personName) ?? NSNull()
                report["transcript"] = transcript.lines.map {
                    "[\(Formatters.clock($0.start))] \($0.speakerIndex.map(Transcript.personName) ?? "-") / \(transcript.title(of: $0)): \($0.text)"
                }
            }
            finish(report, to: reportURL)
        }
    }

    private static func fileReport(_ url: URL) -> [String: Any] {
        guard FileManager.default.fileExists(atPath: url.path) else { return ["exists": false] }
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        guard let file = try? AVAudioFile(forReading: url) else {
            return ["exists": true, "bytes": size, "readable": false]
        }
        let format = file.processingFormat
        var peak: Float = 0
        var sumSquares: Double = 0
        var samples = 0
        let chunk: AVAudioFrameCount = 8192
        while file.framePosition < file.length,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) {
            guard (try? file.read(into: buffer, frameCount: chunk)) != nil, buffer.frameLength > 0,
                  let channels = buffer.floatChannelData else { break }
            for channel in 0..<Int(format.channelCount) {
                for frame in 0..<Int(buffer.frameLength) {
                    let value = channels[channel][frame]
                    peak = max(peak, abs(value))
                    sumSquares += Double(value * value)
                }
            }
            samples += Int(buffer.frameLength) * Int(format.channelCount)
        }
        let rms = samples > 0 ? (sumSquares / Double(samples)).squareRoot() : 0
        return [
            "exists": true,
            "bytes": size,
            "readable": true,
            "seconds": Double(file.length) / file.fileFormat.sampleRate,
            "sampleRate": file.fileFormat.sampleRate,
            "channels": format.channelCount,
            "peak": peak,
            "rmsDb": rms > 0 ? 20 * log10(rms) : -160,
        ]
    }

    private static func finish(_ report: [String: Any], to url: URL) {
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: url)
        }
        NSApp.terminate(nil)
    }
}
#endif
