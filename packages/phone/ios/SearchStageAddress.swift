import ArdiaBrowser
import UIKit

struct StageAddressPicture {
  let image: UIImage
  let size: CGSize
  let host: CGRect
}

final class StageAddressText: UIView {
  private let opening = UIView()
  private let host: CGRect

  static let glyphOverhang: CGFloat = 1

  init(picture: StageAddressPicture) {
    host = picture.host
    super.init(frame: CGRect(origin: .zero, size: picture.size))
    isUserInteractionEnabled = false
    accessibilityElementsHidden = true
    let image = UIImageView(image: picture.image)
    image.frame = bounds
    addSubview(image)
    opening.backgroundColor = .black
    opening.frame = hostOpening
    mask = opening
    layer.anchorPoint = CGPoint(x: host.minX / bounds.width, y: host.midY / bounds.height)
  }

  required init?(coder: NSCoder) { nil }

  private var hostOpening: CGRect {
    CGRect(x: host.minX - Self.glyphOverhang, y: 0, width: host.width + Self.glyphOverhang * 2, height: bounds.height)
  }

  func widen() { opening.frame = bounds }

  func narrow() { opening.frame = hostOpening }
}

extension SearchStageView {
  func addressPicture(of view: CompletingFieldView, host: CGRect) -> StageAddressPicture? {
    let field = view.field
    guard field.isFirstResponder, view.bounds.width > 0, view.bounds.height > 0 else { return nil }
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
    return StageAddressPicture(image: image, size: field.bounds.size, host: host)
  }

  func aimLeadWords(plainAllowed: Bool = false) {
    guard travelling, let lead, !lead.aimed, let field = panelField, let landing = wordsLanding(in: field) else { return }
    guard landing.picture != nil || plainAllowed else { return }
    if PhoneTestBuild.isOn { NSLog("PAGELAB address aim picture=%d at=%.4f", landing.picture == nil ? 0 : 1, CACurrentMediaTime()) }
    lead.aimWords(at: landing)
  }
}
