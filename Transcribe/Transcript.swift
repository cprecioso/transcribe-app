import Foundation

struct Word: Equatable {
  var text: String
  var start: TimeInterval
  var end: TimeInterval
}

/// One result from the transcriber, usually about a sentence.
struct Segment: Identifiable, Equatable {
  let id: Int
  var words: [Word]

  var text: String {
    words.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

struct WordPosition: Hashable {
  var segment: Int
  var word: Int
}

extension [Segment] {
  /// The last word that has started at the given time.
  func position(at time: TimeInterval) -> WordPosition? {
    // Seeking can land slightly before the requested time.
    let time = time + 0.02
    guard
      let segment = lastIndex(where: { ($0.words.first?.start ?? .infinity) <= time }),
      let word = self[segment].words.lastIndex(where: { $0.start <= time })
    else { return nil }
    return WordPosition(segment: segment, word: word)
  }

  var plainText: String {
    map(\.text).joined(separator: " ")
  }

  var srt: String {
    enumerated().map { index, segment in
      """
      \(index + 1)
      \(srtTimestamp(segment.words.first?.start ?? 0)) --> \(srtTimestamp(segment.words.last?.end ?? 0))
      \(segment.text)


      """
    }.joined()
  }
}

private func srtTimestamp(_ time: TimeInterval) -> String {
  let millis = Int((time * 1000).rounded())
  return String(
    format: "%02d:%02d:%02d,%03d",
    millis / 3_600_000, millis / 60_000 % 60, millis / 1000 % 60, millis % 1000)
}
