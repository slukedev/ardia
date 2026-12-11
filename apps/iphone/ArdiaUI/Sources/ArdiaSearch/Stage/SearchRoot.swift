import ArdiaDesign
import ArdiaShell
import SwiftUI

public struct SearchRoot: View {
  @Environment(AppModel.self) private var model
  @Environment(\.presentationNamespace) private var presentationNamespace
  @State private var rider = KeyboardRider()

  public init() {}

  public var body: some View {
    if let session = model.shell.search ?? model.lingeringSearch {
      KeyboardRiding(
        rider: rider,
        content: SearchStage(model: model, session: session, rider: rider, generation: model.searchGeneration)
          .id(model.searchGeneration)
          .environment(model)
          .environment(\.haptics, model.haptics)
          .environment(\.presentationNamespace, presentationNamespace)
      )
      .ignoresSafeArea()
    }
  }
}
