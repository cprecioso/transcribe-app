import Speech
import SwiftUI

/// Languages are stored and compared as BCP 47 identifiers (e.g. `en-US`).
enum Languages {
  static let defaultKey = "defaultLanguage"

  static func supported() async -> [String] {
    await SpeechTranscriber.supportedLocales
      .map { $0.identifier(.bcp47) }
      .sorted { name(of: $0).localizedStandardCompare(name(of: $1)) == .orderedAscending }
  }

  /// The language chosen in Settings, or the closest one to the system's if there's none.
  static func preferred() async -> String? {
    let stored = UserDefaults.standard.string(forKey: defaultKey) ?? ""
    // Not Locale.current, which follows the languages this app is localized in.
    let candidates = stored.isEmpty ? Locale.preferredLanguages : [stored]
    for candidate in candidates {
      let locale = Locale(identifier: candidate)
      if let match = await SpeechTranscriber.supportedLocale(equivalentTo: locale) {
        return match.identifier(.bcp47)
      }
    }
    return nil
  }

  static func name(of identifier: String) -> String {
    Locale.current.localizedString(forIdentifier: identifier) ?? identifier
  }
}

struct SettingsView: View {
  @AppStorage(Languages.defaultKey) private var language = ""
  @State private var languages: [String] = []

  var body: some View {
    Form {
      Picker("Default language", selection: $language) {
        Text("System").tag("")
        Divider()
        ForEach(languages, id: \.self) { Text(Languages.name(of: $0)).tag($0) }
      }
    }
    .formStyle(.grouped)
    .scrollDisabled(true)
    .frame(width: 400)
    .fixedSize()
    .task { languages = await Languages.supported() }
  }
}
