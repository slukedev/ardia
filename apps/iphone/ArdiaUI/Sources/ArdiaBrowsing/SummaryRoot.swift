#if canImport(UIKit)
import ArdiaDesign
import ArdiaShell
import ArdiaWeb
import SwiftUI

public struct SummaryRoot: View {
  @Environment(AppModel.self) private var model
  private let session: WebSession

  public init(session: WebSession = .shared) {
    self.session = session
  }

  public var body: some View {
    if let tab = session.liveTab, let summary = tab.state.summary {
      SummaryStage(
        phase: summary, title: tab.state.title, host: tab.state.barHost, isPrivate: tab.isPrivate,
        share: { text in TextShare.present(text) },
        close: { model.send(.dismissCover) }
      )
      .onDisappear { tab.closeSummary() }
    } else {
      Color(uiColor: .systemBackground)
        .ignoresSafeArea()
        .onAppear { model.send(.dismissCover) }
    }
  }
}
#endif
