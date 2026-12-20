import AVFoundation
import Observation

/// Plays through AVAudioEngine because AVAudioPlayer ignores seeks in some formats, like Ogg:
/// it reports the new time, but plays from the start.
@Observable
final class AudioPlayer {
  private(set) var currentTime: TimeInterval = 0
  private(set) var duration: TimeInterval = 0
  private(set) var isPlaying = false

  @ObservationIgnored private let engine = AVAudioEngine()
  @ObservationIgnored private let node = AVAudioPlayerNode()
  @ObservationIgnored private var file: AVAudioFile?
  /// Where in the file the node started playing, as its own clock starts from zero.
  @ObservationIgnored private var startTime: TimeInterval = 0
  @ObservationIgnored private var ticker: Task<Void, Never>?

  var isLoaded: Bool { duration > 0 }

  func load(_ url: URL) {
    guard file == nil, let file = try? AVAudioFile(forReading: url), file.length > 0 else { return }
    self.file = file
    duration = Double(file.length) / file.processingFormat.sampleRate
    engine.attach(node)
    engine.connect(node, to: engine.mainMixerNode, format: file.processingFormat)
  }

  func togglePlayback() {
    isPlaying ? pause() : play()
  }

  func seek(to time: TimeInterval) {
    currentTime = min(max(time, 0), duration)
    if isPlaying { startNode() }
  }

  func play() {
    guard isLoaded else { return }
    if currentTime >= duration { currentTime = 0 }
    startNode()
    guard isPlaying else { return }
    ticker?.cancel()
    ticker = Task { [weak self] in
      while !Task.isCancelled {
        guard let self, self.tick() else { return }
        try? await Task.sleep(for: .milliseconds(33))
      }
    }
  }

  func pause() {
    if isPlaying { currentTime = min(nodeTime, duration) }
    stop()
  }

  private func stop() {
    ticker?.cancel()
    node.stop()
    // Not paused, as that can leave a bit of old audio to be heard on the next play.
    engine.stop()
    isPlaying = false
  }

  /// Plays from `currentTime` to the end of the file.
  private func startNode() {
    guard let file else { return }
    node.stop()
    startTime = currentTime
    let start = AVAudioFramePosition(currentTime * file.processingFormat.sampleRate)
    let count = file.length - start
    do {
      if !engine.isRunning { try engine.start() }
      if count > 0 {
        node.scheduleSegment(
          file, startingFrame: start, frameCount: AVAudioFrameCount(count), at: nil)
      }
      node.play()
      isPlaying = true
    } catch {
      isPlaying = false
    }
  }

  private var nodeTime: TimeInterval {
    guard let time = node.lastRenderTime, let played = node.playerTime(forNodeTime: time)
    else { return currentTime }
    return startTime + max(Double(played.sampleTime) / played.sampleRate, 0)
  }

  /// Returns whether playback is still going.
  private func tick() -> Bool {
    // The engine stops by itself when the output device changes, such as when unplugging headphones.
    if !engine.isRunning {
      startNode()
      return isPlaying
    }
    currentTime = min(nodeTime, duration)
    if currentTime >= duration {
      stop()
      currentTime = 0
    }
    return isPlaying
  }
}
