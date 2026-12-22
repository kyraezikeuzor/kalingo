#if DEBUG
import SwiftUI

/// The app icon, drawn from the same bird. Launch with `-demoIcon /path/icon.png` to export it.
struct IconArt: View {
    var body: some View {
        Canvas { c, s in
            let k = s.width / 200
            c.scaleBy(x: k, y: k)
            c.fill(Path(CGRect(x: 0, y: 0, width: 200, height: 200)), with: .color(Color(hex: 0x7CC5E8)))
            c.fill(Path(ellipseIn: CGRect(x: 18, y: 14, width: 164, height: 164)), with: .color(Color(hex: 0x9ED9F0)))
            c.fill(Path(ellipseIn: CGRect(x: -60, y: 158, width: 320, height: 160)), with: .color(Color(hex: 0x4CA663)))
            c.translateBy(x: 100, y: 112)
            c.scaleBy(x: 1.12, y: 1.12)
            c.translateBy(x: -100, y: -112)
            c.translateBy(x: 0, y: 6)
            BirdPainter.bird(&c, stage: .adult, pose: BirdPose(), accessory: nil, shadow: true, parts: BirdPart.allCases.filter { $0 != .tail })
        }
        .frame(width: 1024, height: 1024)
    }

    @MainActor static func export(to path: String) {
        let r = ImageRenderer(content: IconArt())
        r.scale = 1
        r.isOpaque = true
        try? r.uiImage?.pngData()?.write(to: URL(fileURLWithPath: path))
    }
}
#endif
