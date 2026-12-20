import Testing

@testable import Transcribe

@Suite struct TranscriptTests {
  let segments = [
    Segment(
      id: 0,
      words: [
        Word(text: "Hello", start: 0.5, end: 0.9),
        Word(text: " there.", start: 0.9, end: 1.25),
      ]),
    Segment(id: 1, words: [Word(text: " Bye.", start: 3661.5, end: 3662.0)]),
  ]

  @Test func findsTheSpokenWord() {
    #expect(segments.position(at: 0) == nil)
    #expect(segments.position(at: 0.5) == WordPosition(segment: 0, word: 0))
    #expect(segments.position(at: 1) == WordPosition(segment: 0, word: 1))
    // In a silence, stay on the last word
    #expect(segments.position(at: 100) == WordPosition(segment: 0, word: 1))
    #expect(segments.position(at: 4000) == WordPosition(segment: 1, word: 0))
  }

  @Test func toleratesSeekingSlightlyEarly() {
    #expect(segments.position(at: 0.89) == WordPosition(segment: 0, word: 1))
  }

  @Test func exportsPlainText() {
    #expect(segments.plainText == "Hello there. Bye.")
  }

  @Test func exportsSubtitles() {
    #expect(
      segments.srt == """
        1
        00:00:00,500 --> 00:00:01,250
        Hello there.

        2
        01:01:01,500 --> 01:01:02,000
        Bye.


        """)
  }

  @Test func emptyTranscript() {
    let empty: [Segment] = []
    #expect(empty.position(at: 1) == nil)
    #expect(empty.plainText.isEmpty)
    #expect(empty.srt.isEmpty)
  }
}
