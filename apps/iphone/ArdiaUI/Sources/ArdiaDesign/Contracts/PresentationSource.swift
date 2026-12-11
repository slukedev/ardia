import SwiftUI

nonisolated public enum PresentationSourceID: String, Hashable, Sendable {
  case pageMenu
  case settings
  case spaces
  case downloads
  case voice
  case reader
}

nonisolated extension EnvironmentValues {
  @Entry public var presentationNamespace: Namespace.ID?
}

extension View {
  public func presentationSource(_ id: PresentationSourceID, isActive: Bool = true) -> some View {
    modifier(PresentationSourceModifier(id: id, isActive: isActive))
  }
}

private struct InactivePresentationSource: Hashable {
  let id: PresentationSourceID
}

private struct PresentationSourceModifier: ViewModifier {
  let id: PresentationSourceID
  let isActive: Bool

  @Environment(\.presentationNamespace) private var namespace

  func body(content: Content) -> some View {
    if let namespace {
      content.matchedTransitionSource(id: isActive ? AnyHashable(id) : AnyHashable(InactivePresentationSource(id: id)), in: namespace)
    } else {
      content
    }
  }
}
