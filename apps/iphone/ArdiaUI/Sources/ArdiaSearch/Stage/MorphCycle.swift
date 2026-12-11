nonisolated enum MorphPhase: Equatable {
  case anchored
  case open
  case closing
  case leaving
}

nonisolated struct MorphCycle: Equatable {
  private(set) var phase = MorphPhase.anchored
  private(set) var token = 0

  var isOpen: Bool { phase == .open }

  mutating func open() {
    guard phase == .anchored else { return }
    phase = .open
    token += 1
  }

  mutating func close() -> Int? {
    guard phase == .open else { return nil }
    phase = .closing
    token += 1
    return token
  }

  mutating func reopen() -> Bool {
    guard phase == .closing else { return false }
    phase = .open
    token += 1
    return true
  }

  mutating func leave() -> Int? {
    guard phase == .open else { return nil }
    phase = .leaving
    token += 1
    return token
  }

  mutating func land(_ landing: Int) -> Bool {
    guard phase == .closing || phase == .leaving, landing == token else { return false }
    phase = .anchored
    return true
  }
}
