import SwiftUI
import UniformTypeIdentifiers

struct PlayerView: View {
  let url: URL

  @State private var player = AudioPlayer()
  @State private var transcriber = Transcriber()
  @State private var languages: [String] = []
  @State private var language: String?
  @State private var attempt = 0
  @State private var export: TextExport?

  var body: some View {
    // Stacked rather than overlaid: words behind the controls would still receive clicks.
    VStack(spacing: 0) {
      TranscriptView(
        transcriber: transcriber, player: player, needsLanguage: language == nil,
        onRetry: {
          player.load(url)
          attempt += 1
        }
      )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
      VStack(spacing: 8) {
        PlaybackControls(player: player)
        HStack {
          languagePicker
          Spacer(minLength: 0)
          PhaseProgress(phase: transcriber.phase)
          exportMenu
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .glassEffect(in: .rect(cornerRadius: 20))
      .padding(12)
    }
      .frame(minWidth: 340, minHeight: 220)
      .containerBackground(.regularMaterial, for: .window)
      .fileExporter(
        isPresented: Binding(get: { export != nil }, set: { if !$0 { export = nil } }),
        document: export,
        contentType: export?.type ?? .plainText,
        defaultFilename: url.deletingPathExtension().lastPathComponent
      ) { _ in }
      .task {
        player.load(url)
        languages = await Languages.supported()
        if language == nil { language = await Languages.preferred() }
      }
      .task(id: [language, String(attempt)]) {
        if let language { await transcriber.run(url: url, language: language) }
      }
      .onDisappear { player.pause() }
  }

  private var languagePicker: some View {
    Picker("Language", selection: $language) {
      if language == nil { Text("Language").tag(String?.none) }
      ForEach(languages, id: \.self) { Text(Languages.name(of: $0)).tag(Optional($0)) }
    }
    .labelsHidden()
    .buttonStyle(.borderless)
    .controlSize(.small)
    .fixedSize()
    .help("Transcript language")
  }

  private var exportMenu: some View {
    Menu("Export", systemImage: "square.and.arrow.up") {
      Button("Copy Transcript") {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(transcriber.segments.plainText, forType: .string)
      }
      Divider()
      Button("Save as Text…") {
        export = TextExport(text: transcriber.segments.plainText, type: .plainText)
      }
      Button("Save as Subtitles (SRT)…") {
        export = TextExport(text: transcriber.segments.srt, type: .srt)
      }
    }
    .labelStyle(.iconOnly)
    .menuStyle(.borderlessButton)
    .menuIndicator(.hidden)
    .fixedSize()
    .help("Export transcript")
    .disabled(!isDone || transcriber.segments.isEmpty)
  }

  private var isDone: Bool {
    if case .done = transcriber.phase { true } else { false }
  }
}

private struct PhaseProgress: View {
  let phase: Transcriber.Phase

  var body: some View {
    switch phase {
    case .downloading(let fraction): bar("Downloading", fraction)
    case .transcribing(let fraction): bar("Transcribing", fraction)
    default: EmptyView()
    }
  }

  private func bar(_ title: LocalizedStringKey, _ fraction: Double) -> some View {
    // Long language names or translations may not leave enough space for the title.
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 6) {
        Text(title).lineLimit(1).fixedSize()
        indicator(fraction)
      }
      indicator(fraction)
    }
    .font(.caption)
    .foregroundStyle(.secondary)
    .controlSize(.small)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(title)
    .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
  }

  private func indicator(_ fraction: Double) -> some View {
    HStack(spacing: 6) {
      ProgressView(value: min(max(fraction, 0), 1)).frame(width: 60)
      Text(fraction, format: .percent.precision(.fractionLength(0)))
        .monospacedDigit()
        .frame(width: 36, alignment: .trailing)
    }
  }
}

private struct PlaybackControls: View {
  let player: AudioPlayer

  var body: some View {
    HStack(spacing: 12) {
      Button(action: player.togglePlayback) {
        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
          .font(.title2)
          .frame(width: 24, height: 24)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .keyboardShortcut(.space, modifiers: [])
      .accessibilityLabel(player.isPlaying ? "Pause" : "Play")

      Text(format(player.currentTime))
      Slider(
        value: Binding(get: { player.currentTime }, set: { player.seek(to: $0) }),
        in: 0...max(player.duration, 0.01)
      )
      .controlSize(.small)
      .accessibilityLabel("Position")
      Text(format(player.duration))
    }
    .font(.caption.monospacedDigit())
    .disabled(!player.isLoaded)
  }

  private func format(_ time: TimeInterval) -> String {
    let pattern: Duration.TimeFormatStyle.Pattern =
      player.duration >= 3600 ? .hourMinuteSecond : .minuteSecond
    return Duration.seconds(time.rounded(.down)).formatted(.time(pattern: pattern))
  }
}

nonisolated struct TextExport: FileDocument {
  static let readableContentTypes: [UTType] = [.plainText, .srt]

  var text: String
  var type: UTType

  init(text: String, type: UTType) {
    self.text = text
    self.type = type
  }

  init(configuration: ReadConfiguration) throws {
    throw CocoaError(.featureUnsupported)
  }

  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: Data(text.utf8))
  }
}

extension UTType {
  nonisolated static let srt = UTType(filenameExtension: "srt", conformingTo: .text) ?? .plainText
}
