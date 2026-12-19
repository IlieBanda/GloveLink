import AVFoundation
import SwiftUI

final class MirrorSurface: UIView {
  let video = AVSampleBufferDisplayLayer()
  override init(frame: CGRect) {
    super.init(frame: frame)
    clipsToBounds = true
    backgroundColor = .black
    video.videoGravity = .resize
    layer.addSublayer(video)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func layoutSubviews() {
    super.layoutSubviews()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    video.frame = CGRect(x: 0, y: 0, width: bounds.width * 2, height: bounds.height)
    CATransaction.commit()
  }
  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil { setMirrorRenderer(video.sampleBufferRenderer) }
  }
}
struct Mirror: UIViewRepresentable {
  func makeUIView(context: Context) -> MirrorSurface { MirrorSurface(frame: .zero) }
  func updateUIView(_ view: MirrorSurface, context: Context) {}
}
struct Spectator: View {
  let meter: String
  @Environment(\.dismiss) var dismiss
  var body: some View {
    ZStack(alignment: .topTrailing) {
      Color.black.ignoresSafeArea()
      Mirror().aspectRatio(1, contentMode: .fit).frame(maxWidth: .infinity, maxHeight: .infinity)
      Button {
        dismiss()
      } label: {
        Image(systemName: "arrow.down.right.and.arrow.up.left").padding().background(
          .ultraThinMaterial, in: Circle())
      }.padding().accessibilityLabel("Свернуть")
    }.overlay(alignment: .topLeading) {
      if !meter.isEmpty {
        Text(meter).font(.headline.monospacedDigit()).foregroundStyle(.white).padding(12)
          .background(.black.opacity(0.72), in: Capsule()).padding()
      }
    }
  }
}
