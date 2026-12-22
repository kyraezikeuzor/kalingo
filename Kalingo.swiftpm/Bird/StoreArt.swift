#if DEBUG
import SwiftUI

/// App Store and marketing images: real screenshots set in the app's own scenery.
/// Put screenshots in `<folder>/screens`, then launch in the simulator with `-demoStore <folder>`. See marketing/README.md.
struct StoreArt: View {
    struct Slide {
        let shot: String, title: String, part: DayPart
        var golden = false
        var bird: BirdStage?
        var mood = BirdMood.happy
        var accessory: Accessory?
        var left = false
    }

    static let slides = [
        Slide(shot: "home", title: "One Igbo phrase\na day", part: .morning),
        Slide(shot: "hatching", title: "Hatch a bird.\nHelp it grow.", part: .afternoon, bird: .hatchling, mood: .celebrating),
        Slide(shot: "build", title: "Hear it. Build it.\nRemember it.", part: .sunset, bird: .fledgling, mood: .encouraging, left: true),
        Slide(shot: "speaking", title: "Say it out loud,\njust for you", part: .afternoon, bird: .chick, mood: .listening),
        Slide(shot: "learn", title: "83 phrases for\nfamily and home", part: .morning, golden: true, bird: .adult, left: true),
        Slide(shot: "night", title: "Be ready for the\nnext call home", part: .night),
    ]

    let slide: Slide
    let shot: UIImage
    let size: CGSize

    private var pad: Bool { size.width > 600 }

    var body: some View {
        let phone = size.width * (pad ? 0.7 : slide.bird == nil ? 0.8 : 0.74)
        ZStack(alignment: .top) {
            HomeScene(part: slide.part, golden: slide.golden, horizon: 0.72, clearSky: true)
            Text(slide.title)
                .font(.system(size: pad ? 84 : 47, weight: .heavy, design: .rounded))
                .lineSpacing(-2)
                .multilineTextAlignment(.center)
                .foregroundStyle(slide.part == .night ? Color.white : Color(hex: 0x3B2F2A))
                .fixedSize()
                .padding(.top, pad ? 84 : 72)
            DeviceShot(image: shot, width: phone, pad: pad)
                .padding(.top, pad ? 330 : 226)
            if let bird = slide.bird {
                let w = size.width * (pad ? 0.27 : 0.4)
                BirdView(stage: bird, mood: slide.mood, accessory: slide.accessory)
                    .frame(width: w, height: w * 1.1)
                    .position(x: slide.left ? w * 0.48 : size.width - w * 0.48, y: size.height - w * 0.62)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipped()
        .environment(\.calmMotion, true)
        .environment(\.colorScheme, .light)
        .environment(\.dynamicTypeSize, .large)
    }

    @MainActor static func export(folder: String) {
        for (kind, size, scale) in [("iphone", CGSize(width: 440, height: 956), 3.0), ("ipad", CGSize(width: 1032, height: 1376), 2.0)] {
            func load(_ name: String) -> UIImage? { UIImage(contentsOfFile: "\(folder)/screens/\(kind)/\(name).png") }
            for (i, slide) in slides.enumerated() {
                guard let shot = load(slide.shot) else { continue }
                save(StoreArt(slide: slide, shot: shot, size: size), scale, true, "\(folder)/app-store/\(kind)/\(i + 1)-\(slide.shot).png")
                if kind == "iphone" {
                    save(DeviceShot(image: shot, width: 380, pad: false).padding(30), 3, false, "\(folder)/framed/\(slide.shot).png")
                }
            }
            if kind == "iphone", let a = load("home"), let b = load("learn"), let c = load("night") {
                save(Banner(shots: [b, a, c]), 2, true, "\(folder)/banner.png")
            }
        }
    }

    @MainActor private static func save(_ view: some View, _ scale: CGFloat, _ opaque: Bool, _ path: String) {
        let r = ImageRenderer(content: view)
        r.scale = scale
        r.isOpaque = opaque
        try? r.uiImage?.pngData()?.write(to: URL(fileURLWithPath: path))
    }
}

/// A screenshot inside a plain device outline.
private struct DeviceShot: View {
    let image: UIImage
    let width: CGFloat
    let pad: Bool

    var body: some View {
        let bezel = width * (pad ? 0.022 : 0.028), radius = width * (pad ? 0.045 : 0.15)
        Image(uiImage: image).resizable().interpolation(.high)
            .frame(width: width - bezel * 2, height: (width - bezel * 2) * image.size.height / image.size.width)
            .clipShape(RoundedRectangle(cornerRadius: radius - bezel, style: .continuous))
            .padding(bezel)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color(hex: 0x1D1A17)))
            .shadow(color: .black.opacity(0.22), radius: width * 0.05, y: width * 0.03)
    }
}

/// A wide picture for page headers.
private struct Banner: View {
    let shots: [UIImage]

    var body: some View {
        ZStack {
            HomeScene(part: .morning, horizon: 0.66, clearSky: true).scaleEffect(x: -1)
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Kalingo").font(.system(size: 76, weight: .heavy, design: .rounded))
                    Text("One Igbo phrase a day.").font(.system(size: 27, weight: .bold, design: .rounded))
                }.foregroundStyle(Color(hex: 0x3B2F2A)).fixedSize().padding(.leading, 70).padding(.bottom, 60)
                Spacer()
            }
            ForEach(0..<shots.count, id: \.self) { i in
                DeviceShot(image: shots[i], width: i == 1 ? 210 : 180, pad: false)
                    .position(x: 530 + CGFloat(i) * 172, y: i == 1 ? 262 : 300)
                    .zIndex(i == 1 ? 1 : 0)
            }
        }
        .frame(width: 1000, height: 420).clipped()
        .environment(\.calmMotion, true).environment(\.colorScheme, .light)
    }
}
#endif
