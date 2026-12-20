import AVFoundation
import Observation
import Speech

@Observable
final class Transcriber {
  enum Phase {
    case preparing
    /// Both carry the completed fraction, from 0 to 1.
    case downloading(Double)
    case transcribing(Double)
    case done
    case failed(String)
  }

  private(set) var phase = Phase.preparing
  private(set) var segments: [Segment] = []

  /// Transcribes the file, replacing any previous transcript. Cancel the calling task to stop.
  func run(url: URL, language: String) async {
    phase = .preparing
    segments = []
    do {
      try await transcribe(url: url, language: language)
      try Task.checkCancellation()
      phase = .done
    } catch {
      // When cancelled, a newer run may already own the state.
      if !Task.isCancelled { phase = .failed(error.localizedDescription) }
    }
  }

  private func transcribe(url: URL, language: String) async throws {
    // Checked up front: the results never end if the analyzer fails before it starts.
    guard let file = try? AVAudioFile(forReading: url) else { throw TranscriberError.unreadableFile }
    guard file.length > 0 else { throw TranscriberError.emptyFile }

    guard
      let locale = await SpeechTranscriber.supportedLocale(
        equivalentTo: Locale(identifier: language))
    else { throw TranscriberError.unsupportedLanguage }

    let transcriber = SpeechTranscriber(
      locale: locale,
      transcriptionOptions: [],
      reportingOptions: [],
      attributeOptions: [.audioTimeRange]
    )

    Self.localesInUse.append(locale)
    defer { Self.localesInUse.remove(at: Self.localesInUse.firstIndex(of: locale)!) }
    try await Self.reserve(locale)

    if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
      try Task.checkCancellation()
      try await download(request)
    }
    try Task.checkCancellation()
    phase = .transcribing(0)
    let duration = Double(file.length) / file.processingFormat.sampleRate

    let analyzer = SpeechAnalyzer(modules: [transcriber])
    try await withTaskCancellationHandler {
      async let analysis: Void = Self.analyze(url: url, with: analyzer)
      for try await result in transcriber.results {
        try Task.checkCancellation()
        append(result)
        phase = .transcribing(min(result.range.end.seconds / duration, 1))
      }
      try await analysis
    } onCancel: {
      Task { await analyzer.cancelAndFinishNow() }
    }
  }

  /// Languages being transcribed right now, in any window.
  private static var localesInUse: [Locale] = []

  private static var lastReservation: Task<Void, any Error>?

  /// The system only lets an app reserve a few languages at once, and each one we transcribe
  /// takes a place, so this releases unused ones to make room, but never the default language.
  private static func reserve(_ locale: Locale) async throws {
    // One at a time, or several windows could count on the same free place.
    let previous = lastReservation
    let reservation = Task {
      _ = await previous?.result
      let reserved = await AssetInventory.reservedLocales
      guard !reserved.contains(locale) else { return }
      let excess = reserved.count + 1 - AssetInventory.maximumReservedLocales
      if excess > 0 {
        let preferred = await Languages.preferred()
        let unused = reserved.filter {
          !localesInUse.contains($0) && $0.identifier(.bcp47) != preferred
        }
        guard unused.count >= excess else { throw TranscriberError.tooManyLanguages }
        for locale in unused.prefix(excess) {
          await AssetInventory.release(reservedLocale: locale)
        }
      }
      try await AssetInventory.reserve(locale: locale)
    }
    lastReservation = reservation
    try await reservation.value
  }

  private func download(_ request: AssetInstallationRequest) async throws {
    phase = .downloading(0)
    let progress = request.progress
    let reporter = Task {
      while !Task.isCancelled {
        phase = .downloading(progress.fractionCompleted)
        try await Task.sleep(for: .milliseconds(100))
      }
    }
    // Also stops reporting when a newer run takes over, as this one is cancelled first.
    defer { reporter.cancel() }
    try await withTaskCancellationHandler {
      try await request.downloadAndInstall()
    } onCancel: {
      reporter.cancel()
    }
  }

  @concurrent
  private static func analyze(url: URL, with analyzer: SpeechAnalyzer) async throws {
    do {
      let file = try AVAudioFile(forReading: url)
      if let end = try await analyzer.analyzeSequence(from: file) {
        try await analyzer.finalizeAndFinish(through: end)
      } else {
        await analyzer.cancelAndFinishNow()
      }
    } catch {
      await analyzer.cancelAndFinishNow()
      throw error
    }
  }

  private func append(_ result: SpeechTranscriber.Result) {
    var words: [Word] = []
    for run in result.text.runs {
      let text = String(result.text[run.range].characters)
      if let range = run.audioTimeRange {
        words.append(Word(text: text, start: range.start.seconds, end: range.end.seconds))
      } else if words.isEmpty {
        let start = result.range.start.seconds
        words.append(Word(text: text, start: start, end: start))
      } else {
        words[words.count - 1].text += text
      }
    }
    let segment = Segment(id: segments.count, words: words)
    if !segment.text.isEmpty { segments.append(segment) }
  }
}

enum TranscriberError: LocalizedError {
  case unsupportedLanguage
  case tooManyLanguages
  case unreadableFile
  case emptyFile

  var errorDescription: String? {
    switch self {
    case .unsupportedLanguage: String(localized: "This language isn't supported on this Mac.")
    case .tooManyLanguages:
      String(localized: "Too many languages are being transcribed at once. Wait for another file to finish, then try again.")
    case .unreadableFile: String(localized: "This file's audio can't be read.")
    case .emptyFile: String(localized: "This file has no audio.")
    }
  }
}
