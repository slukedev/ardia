import ArdiaDesign
import SwiftUI

struct ZoomFromSource: ViewModifier {
  let namespace: Namespace.ID

  @State private var source: PresentationSourceID?

  init(source: PresentationSourceID?, namespace: Namespace.ID) {
    self.namespace = namespace
    _source = State(initialValue: source)
  }

  func body(content: Content) -> some View {
    #if os(iOS)
    if let source {
      content.navigationTransition(.zoom(sourceID: source, in: namespace))
    } else {
      content
    }
    #else
    content
    #endif
  }
}
