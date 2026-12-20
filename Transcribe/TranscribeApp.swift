import SwiftUI
import UniformTypeIdentifiers

@main
struct TranscribeApp: App {
  var body: some Scene {
    DocumentGroup(viewing: AudioDocument.self) { file in
      if let url = file.fileURL {
        PlayerView(url: url)
      } else {
        ContentUnavailableView("No audio file", systemImage: "waveform")
      }
    }
    .defaultSize(width: 440, height: 400)

    Settings {
      SettingsView()
    }
  }
}

/// Only tells SwiftUI which files we open. The audio itself is streamed from the file's URL,
/// so it's never loaded into memory here.
nonisolated struct AudioDocument: FileDocument {
  static let readableContentTypes: [UTType] = [.audio]

  init(configuration: ReadConfiguration) throws {}

  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    throw CocoaError(.featureUnsupported)
  }
}
