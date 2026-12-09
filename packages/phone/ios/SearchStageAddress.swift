import ArdiaBrowser
import ArdiaDesign
import UIKit

struct StageAddressPicture {
  let image: UIImage
  let size: CGSize
  let host: CGRect
  let pointSize: CGFloat
}

final class StageAddressText: UIView {
  private let opening = UIImageView(image: StageAddressText.feather)
  private let host: CGRect
  let pointSize: CGFloat

  static let glyphOverhang: CGFloat = 1
  static let featherWidth: CGFloat = 18

  private static let feather: UIImage = {
    let width = featherWidth * 2 + 1
    let format = UIGraphicsImageRendererFormat.preferred()
    format.opaque = false
    let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: 1), format: format).image { context in
      let clear = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0)
      let solid = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
      let stops: [CGFloat] = [0, featherWidth / width, (featherWidth + 1) / width, 1]
      guard let space = CGColorSpace(name: CGColorSpace.sRGB), let gradient = CGGradient(colorsSpace: space, colors: [clear, solid, solid, clear] as CFArray, locations: stops) else { return }
      context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: width, y: 0), options: [])
    }
    return image.resizableImage(withCapInsets: UIEdgeInsets(top: 0, left: featherWidth, bottom: 0, right: featherWidth), resizingMode: .stretch)
  }()

  init(picture: StageAddressPicture) {
    host = picture.host
    pointSize = picture.pointSize
    super.init(frame: CGRect(origin: .zero, size: picture.size))
    isUserInteractionEnabled = false
    accessibilityElementsHidden = true
    let image = UIImageView(image: picture.image)
    image.frame = bounds
    addSubview(image)
    opening.frame = hostOpening
    mask = opening
    layer.anchorPoint = CGPoint(x: host.minX / bounds.width, y: host.midY / bounds.height)
  }

  required init?(coder: NSCoder) { nil }

  private var hostOpening: CGRect {
    let reach = Self.glyphOverhang + Self.featherWidth
    return CGRect(x: host.minX - reach, y: 0, width: host.width + reach * 2, height: bounds.height)
  }

  func widen() { opening.frame = bounds.insetBy(dx: -Self.featherWidth - Self.glyphOverhang, dy: 0) }

  func narrow() { opening.frame = hostOpening }
}

extension SearchStageView {
  func addressHost(in view: CompletingFieldView, words: String) -> (host: CGRect, font: UIFont)? {
    let field = view.field
    let text = field.text ?? ""
    guard let range = text.range(of: words) else { return nil }
    let font = field.font ?? .systemFont(ofSize: 17)
    let prefix = (String(text[..<range.lowerBound]) as NSString).size(withAttributes: [.font: font]).width
    let width = (words as NSString).size(withAttributes: [.font: font]).width
    let rect = field.isFirstResponder ? field.editingRect(forBounds: view.bounds) : field.textRect(forBounds: view.bounds)
    let area = rect.minX.isFinite && rect.width.isFinite ? rect : view.bounds
    return (CGRect(x: area.minX + prefix, y: area.minY, width: width, height: area.height), font)
  }

  func addressPicture(of view: CompletingFieldView, host: CGRect) -> StageAddressPicture? {
    let field = view.field
    guard field.isFirstResponder, view.bounds.width > 0, view.bounds.height > 0 else { return nil }
    UIView.performWithoutAnimation { view.layoutIfNeeded() }
    guard field.bounds.size == view.bounds.size else { return nil }
    field.caretAtStart()
    let format = UIGraphicsImageRendererFormat.preferred()
    format.opaque = false
    format.scale = window?.screen.scale ?? 3
    let image = UIGraphicsImageRenderer(bounds: CGRect(origin: .zero, size: field.bounds.size), format: format).image { _ in
      field.drawHierarchy(in: CGRect(origin: .zero, size: field.bounds.size), afterScreenUpdates: true)
    }
    if PhoneTestBuild.isOn, let data = image.pngData() {
      let url = FileManager.default.temporaryDirectory.appendingPathComponent("address-picture.png")
      try? data.write(to: url)
      NSLog("PAGELAB address picture %@ host=%@", url.path, NSCoder.string(for: host))
    }
    return StageAddressPicture(image: image, size: field.bounds.size, host: host, pointSize: field.font?.pointSize ?? 17)
  }

  func aimLeadWords(plainAllowed: Bool = false) {
    guard travelling, let lead, !lead.aimed, let field = panelField, let landing = wordsLanding(in: field) else { return }
    guard landing.picture != nil || plainAllowed else { return }
    if PhoneTestBuild.isOn { NSLog("PAGELAB address aim picture=%d at=%.4f", landing.picture == nil ? 0 : 1, CACurrentMediaTime()) }
    lead.aimWords(at: landing)
  }

  func collapsingAddress() -> StageAddressText? {
    guard let words = addressWords, let view = stageField, view.window != nil, let found = addressHost(in: view, words: words.text) else { return nil }
    view.hideCaret()
    guard let picture = addressPicture(of: view, host: found.host) else { return nil }
    let address = StageAddressText(picture: picture)
    UIView.performWithoutAnimation {
      address.widen()
      address.layer.position = convert(CGPoint(x: found.host.minX, y: found.host.midY), from: view)
      view.field.alpha = 0
    }
    closingAddress = address
    return address
  }

  func collapseAddress(into anchor: StageAnchor, timing: UITimingCurveProvider, duration: TimeInterval) {
    guard let address = closingAddress, let words = addressWords, address.pointSize > 0 else { return }
    let shift = convert(anchor.frame, from: nil).origin
    let opened = words.frame.offsetBy(dx: shift.x - addressAnchorOrigin.x, dy: shift.y - addressAnchorOrigin.y)
    let scale = words.pointSize / address.pointSize
    bringSubviewToFront(address)
    let collapse = UIViewPropertyAnimator(duration: duration, timingParameters: timing)
    collapse.addAnimations {
      address.layer.position = CGPoint(x: opened.minX, y: opened.midY)
      address.transform = CGAffineTransform(scaleX: scale, y: scale)
      address.narrow()
    }
    collapse.startAnimation()
  }

  func fadeClosingAddress() {
    guard let address = closingAddress else { return }
    let fade = Motion.stageHandOff.stageAnimator { address.alpha = 0 }
    fade.startAnimation()
  }

  func dropClosingAddress() {
    guard let address = closingAddress else { return }
    closingAddress = nil
    address.layer.removeAllAnimations()
    address.removeFromSuperview()
    stageField?.field.alpha = 1
  }
}
