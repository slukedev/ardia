import Foundation

nonisolated public struct PendingVoiceSearch: Equatable, Sendable {
  public let id = UUID()
  public let url: ValidatedUrl
  public let isPrivate: Bool

  public init(url: ValidatedUrl, isPrivate: Bool) {
    self.url = url
    self.isPrivate = isPrivate
  }

  public static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
}
