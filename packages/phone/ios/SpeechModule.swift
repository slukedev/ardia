import AVFoundation
import ExpoModulesCore
import Foundation
import Speech
import UIKit

protocol PhoneRecording: AnyObject, Sendable {
  func start(_ events: PhoneSpeechEvents) async throws
  func stop()
}

struct PhoneSpeechEvents: Sendable {
  let text: @Sendable (String, Bool) -> Void
  let level: @Sendable (Double) -> Void
  let failure: @Sendable (String?) -> Void
}

enum PhoneSpeechSession {
  static func activate() throws {
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
    try session.setActive(true, options: .notifyOthersOnDeactivation)
  }

  static func deactivate() {
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }
}

final class PhoneLevelGate: @unchecked Sendable {
  static let interval: CFTimeInterval = 0.05

  private let lock = NSLock()
  private var last: CFTimeInterval = 0

  func open() -> Bool {
    let now = CACurrentMediaTime()
    return lock.withLock {
      guard now - last >= Self.interval else { return false }
      last = now
      return true
    }
  }

  static func level(of buffer: AVAudioPCMBuffer) -> Double {
    guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
    var sum: Float = 0
    for index in 0..<Int(buffer.frameLength) { sum += channel[index] * channel[index] }
    let rms = sqrt(sum / Float(buffer.frameLength))
    let decibels = 20 * log10(max(rms, 0.000_01))
    return Double(min(max((decibels + 50) / 45, 0), 1))
  }
}

final class PhoneAnalyzerRecorder: PhoneRecording, @unchecked Sendable {
  private let transcriber: SpeechTranscriber
  private let analyzer: SpeechAnalyzer
  private let engine = AVAudioEngine()
  private let gate = PhoneLevelGate()
  private let lock = NSLock()
  private var input: AsyncStream<AnalyzerInput>.Continuation?
  private var tapped = false
  private var stopped = false

  private init(locale: Locale) {
    transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
    analyzer = SpeechAnalyzer(modules: [transcriber])
  }

  static func make(for locale: Locale) async -> PhoneAnalyzerRecorder? {
    guard let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else { return nil }
    let made = PhoneAnalyzerRecorder(locale: supported)
    let wanted = supported.identifier(.bcp47)
    if await SpeechTranscriber.installedLocales.contains(where: { $0.identifier(.bcp47) == wanted }) { return made }
    let modules: [any Speech.SpeechModule] = [made.transcriber]
    Task.detached(priority: .utility) {
      if let request = try? await AssetInventory.assetInstallationRequest(supporting: modules) { try? await request.downloadAndInstall() }
    }
    return nil
  }

  static func joined(_ finals: [String], _ volatile: String) -> String {
    (finals + [volatile]).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: " ")
  }

  func start(_ events: PhoneSpeechEvents) async throws {
    let converter = try await AnalyzerInputConverter.converter(compatibleWith: [transcriber] as [any Speech.SpeechModule])
    let (stream, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
    let proceed = lock.withLock { () -> Bool in
      guard !stopped else { return false }
      input = continuation
      return true
    }
    guard proceed else { return }
    let transcriber = transcriber
    Task {
      var finals: [String] = []
      do {
        for try await result in transcriber.results {
          let text = String(result.text.characters)
          if result.isFinal {
            finals.append(text)
            events.text(Self.joined(finals, ""), false)
          } else {
            events.text(Self.joined(finals, text), false)
          }
        }
        events.text(Self.joined(finals, ""), true)
      } catch {
        events.failure("service")
      }
    }
    do {
      try PhoneSpeechSession.activate()
      let node = engine.inputNode
      let gate = gate
      node.installTap(onBus: 0, bufferSize: 1024, format: node.outputFormat(forBus: 0)) { buffer, _ in
        if let converted = try? converter.convert(buffer, at: nil) {
          for item in converted { continuation.yield(item) }
        }
        if gate.open() { events.level(PhoneLevelGate.level(of: buffer)) }
      }
      lock.withLock { tapped = true }
      engine.prepare()
      try engine.start()
      try await analyzer.start(inputSequence: stream)
    } catch {
      stop()
      throw error
    }
  }

  func stop() {
    let (continuation, hadTap): (AsyncStream<AnalyzerInput>.Continuation?, Bool) = lock.withLock {
      guard !stopped else { return (nil, false) }
      stopped = true
      defer { input = nil }
      return (input, tapped)
    }
    if hadTap {
      engine.inputNode.removeTap(onBus: 0)
      engine.stop()
    }
    continuation?.finish()
    let analyzer = analyzer
    Task {
      try? await analyzer.finalizeAndFinishThroughEndOfInput()
      PhoneSpeechSession.deactivate()
    }
  }
}

final class PhoneSpeechRecorder: PhoneRecording, @unchecked Sendable {
  static let speechDomain = "kAFAssistantErrorDomain"
  static let noSpeechCodes: Set<Int> = [203, 1110]
  static let languageCodes: Set<Int> = [1700]

  private let recognizer: SFSpeechRecognizer
  private let engine = AVAudioEngine()
  private let request = SFSpeechAudioBufferRecognitionRequest()
  private let gate = PhoneLevelGate()
  private let lock = NSLock()
  private var task: SFSpeechRecognitionTask?
  private var stopped = false

  init(recognizer: SFSpeechRecognizer) {
    self.recognizer = recognizer
  }

  func start(_ events: PhoneSpeechEvents) async throws {
    do {
      try PhoneSpeechSession.activate()
      request.shouldReportPartialResults = true
      request.addsPunctuation = false
      if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
      let input = engine.inputNode
      let request = request
      let gate = gate
      input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
        request.append(buffer)
        if gate.open() { events.level(PhoneLevelGate.level(of: buffer)) }
      }
      engine.prepare()
      try engine.start()
    } catch {
      stop()
      throw error
    }
    let made = recognizer.recognitionTask(with: request) { result, error in
      if let result {
        events.text(result.bestTranscription.formattedString, result.isFinal)
      } else if let error {
        events.failure(Self.problem(error))
      }
    }
    lock.withLock { task = made }
  }

  func stop() {
    let running: SFSpeechRecognitionTask? = lock.withLock {
      guard !stopped else { return nil }
      stopped = true
      defer { task = nil }
      return task
    }
    engine.inputNode.removeTap(onBus: 0)
    engine.stop()
    request.endAudio()
    running?.finish()
    PhoneSpeechSession.deactivate()
  }

  static func problem(_ error: Error) -> String? {
    let error = error as NSError
    guard error.domain == speechDomain else { return "service" }
    if noSpeechCodes.contains(error.code) { return nil }
    if languageCodes.contains(error.code) { return "language" }
    return "service"
  }
}

final class PhoneFakeRecorder: PhoneRecording, @unchecked Sendable {
  static var transcript: String? {
    guard PhoneTestBuild.isOn, let text = UserDefaults.standard.string(forKey: "ArdiaLabFakeTranscript"), !text.isEmpty else { return nil }
    return text
  }

  static let wordEvery = 6
  static let finalDelay: TimeInterval = 0.15

  private let words: [String]
  private let lock = NSLock()
  private var timer: DispatchSourceTimer?
  private var events: PhoneSpeechEvents?
  private var ticks = 0
  private var spoken = 0

  init(_ text: String) {
    words = text.split(separator: " ").map(String.init)
  }

  func start(_ events: PhoneSpeechEvents) async throws {
    let timer = DispatchSource.makeTimerSource(queue: .global(qos: .userInitiated))
    timer.schedule(deadline: .now() + PhoneLevelGate.interval * 4, repeating: PhoneLevelGate.interval)
    timer.setEventHandler { [weak self] in self?.step() }
    lock.withLock {
      self.events = events
      self.timer = timer
    }
    timer.resume()
  }

  private func step() {
    let (events, level, text): (PhoneSpeechEvents?, Double, String?) = lock.withLock {
      ticks += 1
      let level = 0.45 + 0.35 * sin(Double(ticks) * 0.9) * (spoken < words.count ? 1 : 0.2)
      guard ticks % Self.wordEvery == 0, spoken < words.count else { return (events, level, nil) }
      spoken += 1
      return (events, level, words.prefix(spoken).joined(separator: " "))
    }
    events?.level(level)
    if let text { events?.text(text, false) }
  }

  func stop() {
    let (timer, events, text): (DispatchSourceTimer?, PhoneSpeechEvents?, String) = lock.withLock {
      defer {
        self.timer = nil
        self.events = nil
      }
      return (self.timer, self.events, words.prefix(spoken).joined(separator: " "))
    }
    timer?.cancel()
    guard let events else { return }
    DispatchQueue.global().asyncAfter(deadline: .now() + Self.finalDelay) { events.text(text, true) }
  }
}

enum PhoneSpeechAccess {
  static var recognizer: SFSpeechRecognizer? {
    guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else { return nil }
    return recognizer
  }

  static var hasMicrophone: Bool { AVAudioApplication.shared.recordPermission == .granted }

  static var hasRecognition: Bool { SFSpeechRecognizer.authorizationStatus() == .authorized }

  static var labAccess: String? {
    guard PhoneTestBuild.isOn, let value = UserDefaults.standard.string(forKey: "ArdiaLabSpeechAccess"), ["granted", "denied", "undetermined", "unavailable"].contains(value) else { return nil }
    return value
  }

  static var labAnswer: String? {
    guard PhoneTestBuild.isOn, let value = UserDefaults.standard.string(forKey: "ArdiaLabSpeechAnswer"), ["granted", "denied", "unavailable"].contains(value) else { return nil }
    return value
  }

  static var status: String {
    if let labAccess { return labAccess }
    if PhoneFakeRecorder.transcript != nil { return "granted" }
    guard recognizer != nil else { return "unavailable" }
    let microphone = AVAudioApplication.shared.recordPermission
    let recognition = SFSpeechRecognizer.authorizationStatus()
    if microphone == .denied || recognition == .denied || recognition == .restricted { return "denied" }
    if microphone == .undetermined || recognition == .notDetermined { return "undetermined" }
    return "granted"
  }

  static func request() async -> String {
    if let labAnswer { return labAnswer }
    guard recognizer != nil else { return "unavailable" }
    let recognition = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
      SFSpeechRecognizer.requestAuthorization { status in continuation.resume(returning: status) }
    }
    let microphone = await AVAudioApplication.requestRecordPermission()
    return recognition == .authorized && microphone ? "granted" : "denied"
  }

  @MainActor static func keyboardLocale() -> Locale {
    let skipped: Set<String> = ["dictation", "emoji"]
    if let language = UITextInputMode.activeInputModes.compactMap(\.primaryLanguage).first(where: { !skipped.contains($0) }) { return Locale(identifier: language) }
    return Locale.current
  }

  static func recorder(onDeviceOnly: Bool) async throws -> PhoneRecording {
    if let fake = PhoneFakeRecorder.transcript { return PhoneFakeRecorder(fake) }
    guard hasMicrophone else { throw PagePayloads.error("ERR_NO_MICROPHONE", "Ardia can't use the microphone") }
    guard hasRecognition else { throw PagePayloads.error("ERR_NO_RECOGNITION", "Ardia isn't allowed to recognize speech") }
    let locale = await MainActor.run { keyboardLocale() }
    if let analyzer = await PhoneAnalyzerRecorder.make(for: locale) { return analyzer }
    guard let recognizer = SFSpeechRecognizer(locale: locale) ?? self.recognizer, recognizer.isAvailable else { throw PagePayloads.error("ERR_NO_RECOGNIZER", "Speech recognition isn't available on this iPhone") }
    guard !onDeviceOnly || recognizer.supportsOnDeviceRecognition else { throw PagePayloads.error("ERR_NOT_ON_DEVICE", "Speech recognition for this language needs a server") }
    return PhoneSpeechRecorder(recognizer: recognizer)
  }
}

public final class SpeechModule: Module {
  private let lock = NSLock()
  private var recorder: PhoneRecording?
  private var session = 0
  private var generation = 0
  private var open = true
  private var observers: [NSObjectProtocol] = []

  public func definition() -> ModuleDefinition {
    Name("ArdiaPhoneSpeech")

    Events("onSpeech")

    OnCreate {
      self.watchInterruptions()
    }

    OnDestroy {
      self.lock.withLock { self.open = false }
      self.observers.forEach { NotificationCenter.default.removeObserver($0) }
      self.observers = []
      self.stopRecording()
    }

    AsyncFunction("isAvailable") { () -> Bool in
      PhoneFakeRecorder.transcript != nil || PhoneSpeechAccess.recognizer != nil
    }.runOnQueue(.main)

    AsyncFunction("accessStatus") { () -> String in
      PhoneSpeechAccess.status
    }

    AsyncFunction("requestAccess") { (promise: Promise) in
      Task { promise.resolve(await PhoneSpeechAccess.request()) }
    }

    AsyncFunction("start") { (id: Int, options: [String: Any]?) async throws in
      let mine = self.stopRecording()
      let onDeviceOnly = options?["onDeviceOnly"] as? Bool ?? false
      let made: PhoneRecording
      do {
        made = try await PhoneSpeechAccess.recorder(onDeviceOnly: onDeviceOnly)
      } catch let error as Exception {
        throw error
      } catch {
        throw PagePayloads.error("ERR_SPEECH_START", "The microphone couldn't start")
      }
      let current = self.lock.withLock { () -> Bool in
        guard self.generation == mine, self.open else { return false }
        self.session = id
        self.recorder = made
        return true
      }
      guard current else { return }
      do {
        try await made.start(
          PhoneSpeechEvents(
            text: { [weak self] text, isFinal in self?.send(id, ["type": "text", "session": id, "text": text, "isFinal": isFinal]) },
            level: { [weak self] level in self?.send(id, ["type": "level", "session": id, "level": level]) },
            failure: { [weak self] problem in self?.send(id, ["type": "failure", "session": id, "problem": problem ?? NSNull()]) }
          )
        )
      } catch {
        self.lock.withLock { if self.recorder === made { self.recorder = nil } }
        made.stop()
        throw PagePayloads.error("ERR_SPEECH_START", "The microphone couldn't start")
      }
      let stillCurrent = self.lock.withLock { self.generation == mine }
      if !stillCurrent { made.stop() }
    }

    AsyncFunction("stop") {
      self.finishRecording()
    }
  }

  private func watchInterruptions() {
    let center = NotificationCenter.default
    let interrupted: @Sendable (Notification) -> Void = { [weak self] _ in self?.interrupt() }
    observers = [
      center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] note in
        guard (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue else { return }
        self?.interrupt()
      },
      center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil, using: interrupted),
      center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: nil, using: interrupted),
    ]
  }

  private func interrupt() {
    let id: Int? = lock.withLock { recorder == nil ? nil : session }
    guard let id else { return }
    send(id, ["type": "failure", "session": id, "problem": "interrupted"])
    stopRecording()
  }

  private func send(_ id: Int, _ event: [String: Any]) {
    let current = lock.withLock { open && id == session }
    guard current else { return }
    sendEvent("onSpeech", event)
  }

  private func finishRecording() {
    let running: PhoneRecording? = lock.withLock {
      generation += 1
      defer { recorder = nil }
      return recorder
    }
    running?.stop()
  }

  @discardableResult
  private func stopRecording() -> Int {
    let (running, mine): (PhoneRecording?, Int) = lock.withLock {
      generation += 1
      session = -1
      defer { recorder = nil }
      return (recorder, generation)
    }
    running?.stop()
    return mine
  }
}
