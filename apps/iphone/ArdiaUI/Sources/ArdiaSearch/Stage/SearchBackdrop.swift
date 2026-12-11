import ArdiaDesign
import SwiftUI

nonisolated enum BackdropTiming {
  static let overhang: CGFloat = 480
}

struct SearchBackdrop: View {
  let shown: Bool
  let incognito: Bool

  var body: some View {
    Rectangle()
      .fill(.thickMaterial)
      .padding(.bottom, -BackdropTiming.overhang)
      .opacity(shown ? 1 : 0)
      .incognitoGlassScheme(incognito)
      .allowsHitTesting(false)
  }
}
