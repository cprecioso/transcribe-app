import SwiftUI

struct TranscriptView: View {
  let transcriber: Transcriber
  let player: AudioPlayer
  let needsLanguage: Bool
  let onRetry: () -> Void

  var body: some View {
    let segments = transcriber.segments
    if case .failed(let message) = transcriber.phase {
      ContentUnavailableView {
        Label("Couldn't transcribe", systemImage: "exclamationmark.triangle")
      } description: {
        Text(message)
      } actions: {
        Button("Try Again", action: onRetry)
      }
    } else if needsLanguage {
      ContentUnavailableView("Choose a language", systemImage: "globe")
    } else if case .done = transcriber.phase, segments.isEmpty {
      ContentUnavailableView("No speech found", systemImage: "waveform.slash")
    } else if segments.isEmpty {
      status
    } else {
      transcript(segments)
    }
  }

  private func transcript(_ segments: [Segment]) -> some View {
    let current = segments.position(at: player.currentTime)
    return ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 10) {
          ForEach(segments) { segment in
            SegmentView(
              segment: segment,
              currentWord: current?.segment == segment.id ? current?.word : nil,
              onSelect: { player.seek(to: $0.start) }
            )
            .equatable()
          }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
      }
      .scrollEdgeEffectStyle(.hard, for: .top)
      .onChange(of: current) { old, new in
        if let new { follow(new, from: old, with: proxy) }
      }
    }
  }

  private func follow(_ new: WordPosition, from old: WordPosition?, with proxy: ScrollViewProxy) {
    // While paused, only scroll if it's out of view, so clicking a word doesn't move the text.
    let anchor: UnitPoint? = player.isPlaying ? .center : nil
    if abs(new.segment - (old?.segment ?? 0)) <= 1 {
      withAnimation { proxy.scrollTo(new, anchor: anchor) }
    } else {
      // Far away words don't exist yet in the lazy stack, so bring their segment in first.
      proxy.scrollTo(new.segment, anchor: .top)
      Task { proxy.scrollTo(new, anchor: anchor) }
    }
  }

  @ViewBuilder private var status: some View {
    switch transcriber.phase {
    case .downloading:
      ContentUnavailableView(
        "Downloading language", systemImage: "arrow.down.circle",
        description: Text("This is only needed the first time."))
    case .transcribing:
      ContentUnavailableView("Transcribing…", systemImage: "waveform")
    default:
      ProgressView()
    }
  }
}

struct SegmentView: View, Equatable {
  let segment: Segment
  let currentWord: Int?
  let onSelect: (Word) -> Void

  var body: some View {
    WordLayout(lineSpacing: 5) {
      ForEach(segment.words.indices, id: \.self) { index in
        let word = segment.words[index]
        let isCurrent = index == currentWord
        Button {
          onSelect(word)
        } label: {
          Text(word.text.trimmingCharacters(in: .whitespacesAndNewlines))
            .foregroundStyle(isCurrent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .background {
              if isCurrent {
                RoundedRectangle(cornerRadius: 4).fill(.tint).padding(.horizontal, -2)
              }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .id(WordPosition(segment: segment.id, word: index))
        // Languages like Chinese or Japanese have no spaces between words.
        .layoutValue(key: LeadingSpace.self, value: word.text.first?.isWhitespace == true ? 4 : 0)
      }
    }
    .font(.title3)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  // The closure always does the same for a given segment, so it doesn't count.
  static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.segment == rhs.segment && lhs.currentWord == rhs.currentWord
  }
}

private nonisolated struct LeadingSpace: LayoutValueKey {
  static let defaultValue: CGFloat = 0
}

/// Places words one after another, wrapping lines like text does.
private nonisolated struct WordLayout: Layout {
  var lineSpacing: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let frames = frames(for: subviews, width: proposal.width ?? .infinity)
    return CGSize(
      width: frames.map(\.maxX).max() ?? 0,
      height: frames.map(\.maxY).max() ?? 0)
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    for (subview, frame) in zip(subviews, frames(for: subviews, width: bounds.width)) {
      subview.place(
        at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
        proposal: ProposedViewSize(frame.size))
    }
  }

  private func frames(for subviews: Subviews, width: CGFloat) -> [CGRect] {
    var origin = CGPoint.zero
    var lineHeight: CGFloat = 0
    return subviews.map { subview in
      let size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
      if origin.x > 0 {
        origin.x += subview[LeadingSpace.self]
        // Sizes get rounded, so leave some slack before wrapping.
        if origin.x + size.width > width + 0.5 {
          origin = CGPoint(x: 0, y: origin.y + lineHeight + lineSpacing)
          lineHeight = 0
        }
      }
      let frame = CGRect(origin: origin, size: size)
      origin.x += size.width
      lineHeight = max(lineHeight, size.height)
      return frame
    }
  }
}
