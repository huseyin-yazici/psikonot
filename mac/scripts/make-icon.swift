// Psikonot uygulama simgesini çizer ve Support/AppIcon.icns olarak kaydeder.
//
//   swift scripts/make-icon.swift
//
// Tasarım: petrol yeşili zemin üstünde hafif eğik krem bir not sayfası. Sayfanın ilk
// satırı iki renkli bir ses dalgası (terapist yeşil, danışan bakır), altında yazı
// satırları. "Ses → not" fikrini ve iki kanalı tek bakışta anlatır.
// Ölçüler Apple'ın macOS simge ızgarasına göre: 1024'lük tuvalde 824'lük gövde.
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func drawIcon(size: Int) -> CGImage {
    let s = CGFloat(size) / 1024
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.scaleBy(x: s, y: s)

    // Gövde: köşeleri yumuşak kare, altta hafif gölge.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.28))
    context.addPath(bodyPath)
    context.setFillColor(color(0x1F5F5B))
    context.fillPath()
    context.restoreGState()

    // Zemin: yukarıdan aşağı petrol yeşili geçiş.
    context.saveGState()
    context.addPath(bodyPath)
    context.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: [color(0x2D7C75), color(0x1F5F5B), color(0x163F3C)] as CFArray,
                              locations: [0, 0.55, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    // Üstte çok hafif ışık.
    context.setFillColor(color(0xFFFFFF, 0.06))
    context.fillEllipse(in: CGRect(x: 40, y: 560, width: 944, height: 560))
    context.restoreGState()

    // Not sayfası: krem, hafif sola eğik, gölgeli.
    context.saveGState()
    context.translateBy(x: 512, y: 500)
    context.rotate(by: -0.07)
    let page = CGRect(x: -235, y: -290, width: 470, height: 580)
    let pagePath = CGPath(roundedRect: page, cornerWidth: 46, cornerHeight: 46, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -16), blur: 34, color: color(0x0B2422, 0.45))
    context.addPath(pagePath)
    context.setFillColor(color(0xFAF8F4))
    context.fillPath()
    context.restoreGState()

    // İlk satır: iki konuşmacılı ses dalgası.
    let bars: [CGFloat] = [0.30, 0.55, 0.85, 1.0, 0.70, 0.45, 0.25, 0.40, 0.75, 0.95, 0.60, 0.35]
    let barWidth: CGFloat = 22
    let gap: CGFloat = 12.5
    let totalWidth = CGFloat(bars.count) * barWidth + CGFloat(bars.count - 1) * gap
    let waveCenterY: CGFloat = 150
    for (index, value) in bars.enumerated() {
        let height = 150 * value
        let x = -totalWidth / 2 + CGFloat(index) * (barWidth + gap)
        let rect = CGRect(x: x, y: waveCenterY - height / 2, width: barWidth, height: height)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil))
        context.setFillColor(index < 6 ? color(0x1F5F5B) : color(0xB0703A))
        context.fillPath()
    }

    // Altında yazı satırları.
    let lines: [(CGFloat, CGFloat)] = [(-10, 380), (-75, 330), (-140, 370), (-205, 240)]
    for (y, width) in lines {
        let rect = CGRect(x: -190, y: y, width: width, height: 26)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: 13, cornerHeight: 13, transform: nil))
        context.setFillColor(color(0xD9D3C7))
        context.fillPath()
    }
    context.restoreGState()

    return context.makeImage()!
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = FileManager.default.temporaryDirectory.appending(path: "AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let image = drawIcon(size: base * scale)
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
        try data.write(to: iconset.appending(path: name))
    }
}
// Önizleme için büyük PNG.
let preview = NSBitmapImageRep(cgImage: drawIcon(size: 1024)).representation(using: .png, properties: [:])!
try preview.write(to: root.appending(path: "Support/AppIcon-1024.png"))

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", root.appending(path: "Support/AppIcon.icns").path]
try process.run()
process.waitUntilExit()
print(process.terminationStatus == 0 ? "Hazır: Support/AppIcon.icns" : "iconutil başarısız")
