import ExpoModulesCore
import UIKit

final class GlassGroupView: ExpoView {
  let container = UIVisualEffectView(effect: nil)
  private let edgeElements = UIScrollEdgeElementContainerInteraction()
  var spacing: CGFloat = 12 { didSet { if spacing != oldValue { restyle() } } }
  var incognito = false { didSet { if incognito != oldValue { restyle() } } }
  var followsPageEdge = false { didSet { if followsPageEdge != oldValue { pageScrollViewChanged() } } }

  required init(appContext: AppContext? = nil) {
    super.init(appContext: appContext)
    container.frame = bounds
    addSubview(container)
    edgeElements.edge = .bottom
    restyle()
    PageScrollEdge.follow(self)
  }

  override func mountChildComponentView(_ childComponentView: UIView, index: Int) {
    container.contentView.insertSubview(childComponentView, at: index)
  }

  override func unmountChildComponentView(_ childComponentView: UIView, index: Int) {
    childComponentView.removeFromSuperview()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    container.frame = bounds
  }

  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    guard !isHidden, alpha > 0.01, isUserInteractionEnabled else { return nil }
    for child in container.contentView.subviews.reversed() {
      if let hit = child.hitTest(convert(point, to: child), with: event) { return hit }
    }
    return nil
  }

  func pageScrollViewChanged() {
    let target = followsPageEdge ? PageScrollEdge.current : nil
    edgeElements.scrollView = target
    if target != nil, edgeElements.view == nil {
      container.addInteraction(edgeElements)
    } else if target == nil, edgeElements.view != nil {
      container.removeInteraction(edgeElements)
    }
  }

  private func restyle() {
    let effect = UIGlassContainerEffect()
    effect.spacing = spacing
    container.effect = effect
    container.overrideUserInterfaceStyle = incognito ? .dark : .unspecified
  }
}

public final class GlassGroupModule: Module {
  public func definition() -> ModuleDefinition {
    Name("ArdiaPhoneGlassGroup")

    View(GlassGroupView.self) {
      ViewName("GlassGroup")
      Prop("spacing") { (view: GlassGroupView, value: Double?) in view.spacing = CGFloat(value ?? 12) }
      Prop("incognito") { (view: GlassGroupView, value: Bool?) in view.incognito = value ?? false }
      Prop("followsPageEdge") { (view: GlassGroupView, value: Bool?) in view.followsPageEdge = value ?? false }
    }
  }
}
