import UIKit

@MainActor
enum PageScrollEdge {
  private static weak var scrollView: UIScrollView?
  private static weak var owner: AnyObject?
  private static let groups = NSHashTable<GlassGroupView>.weakObjects()

  static var current: UIScrollView? { scrollView }

  static func offer(_ offered: UIScrollView, from offeredBy: AnyObject) {
    offered.bottomEdgeEffect.style = .soft
    guard scrollView !== offered || owner !== offeredBy else { return }
    scrollView = offered
    owner = offeredBy
    tellGroups()
  }

  static func withdraw(_ withdrawnBy: AnyObject) {
    guard owner === withdrawnBy else { return }
    scrollView = nil
    owner = nil
    tellGroups()
  }

  static func follow(_ group: GlassGroupView) {
    groups.add(group)
  }

  private static func tellGroups() {
    for group in groups.allObjects { group.pageScrollViewChanged() }
  }
}

extension PageView {
  @MainActor
  func offerLivePage() {
    guard window != nil, !parked else { return withdrawLivePage() }
    if let scrollView = hostedWebView?.scrollView { PageScrollEdge.offer(scrollView, from: self) } else { PageScrollEdge.withdraw(self) }
    if let page, !isPrivate { PhoneHandoff.offer(page.url, title: page.title, from: self) } else { PhoneHandoff.withdraw(self) }
  }

  @MainActor
  func withdrawLivePage() {
    PhoneHandoff.withdraw(self)
    PageScrollEdge.withdraw(self)
  }
}
