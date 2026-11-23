// Notchly 앱 아이콘(1024px)을 그린다.
// 실행: swift design/make-icon.swift <출력 PNG 경로>
import AppKit

let size: CGFloat = 1024
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

// macOS 아이콘 격자: 824px 몸체, 가장자리 100px 여백(그림자 자리)
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let corner: CGFloat = 185
let bodyPath = CGPath(roundedRect: body, cornerWidth: corner, cornerHeight: corner, transform: nil)

// 1. 몸체 그림자
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: color(0x000000, 0.35))
ctx.addPath(bodyPath)
ctx.setFillColor(color(0x111326))
ctx.fillPath()
ctx.restoreGState()

// 2. 배경: 남색 → 보라 그라데이션
ctx.saveGState()
ctx.addPath(bodyPath)
ctx.clip()
let background = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                            colors: [color(0x2B2F6B), color(0x5A3A8C), color(0xC0567A)] as CFArray,
                            locations: [0, 0.6, 1])!
ctx.drawLinearGradient(background, start: CGPoint(x: body.minX, y: body.maxY),
                       end: CGPoint(x: body.maxX, y: body.minY), options: [])
// 위쪽 은은한 빛
let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                      colors: [color(0xFFFFFF, 0.22), color(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: body.midX, y: body.maxY), startRadius: 0,
                       endCenter: CGPoint(x: body.midX, y: body.maxY), endRadius: 560, options: [])

// 3. 위쪽 가운데에서 펼쳐진 노치
let notchWidth: CGFloat = 470
let notchHeight: CGFloat = 320
let ear: CGFloat = 34
let bottomRadius: CGFloat = 96
let left = body.midX - notchWidth / 2
let right = body.midX + notchWidth / 2
let top = body.maxY
let bottom = top - notchHeight
let notch = CGMutablePath()
notch.move(to: CGPoint(x: left - ear, y: top))
notch.addQuadCurve(to: CGPoint(x: left, y: top - ear), control: CGPoint(x: left, y: top))
notch.addLine(to: CGPoint(x: left, y: bottom + bottomRadius))
notch.addQuadCurve(to: CGPoint(x: left + bottomRadius, y: bottom), control: CGPoint(x: left, y: bottom))
notch.addLine(to: CGPoint(x: right - bottomRadius, y: bottom))
notch.addQuadCurve(to: CGPoint(x: right, y: bottom + bottomRadius), control: CGPoint(x: right, y: bottom))
notch.addLine(to: CGPoint(x: right, y: top - ear))
notch.addQuadCurve(to: CGPoint(x: right + ear, y: top), control: CGPoint(x: right, y: top))
notch.closeSubpath()

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 40, color: color(0x000000, 0.45))
ctx.addPath(notch)
ctx.setFillColor(color(0x07070C))
ctx.fillPath()
ctx.restoreGState()

// 노치 가장자리의 얇은 빛
ctx.saveGState()
ctx.addPath(notch)
ctx.setStrokeColor(color(0xFFFFFF, 0.10))
ctx.setLineWidth(3)
ctx.strokePath()
ctx.restoreGState()

// 4. 노치 안의 이퀄라이저 막대
let bars: [CGFloat] = [0.45, 0.85, 0.62, 1.0, 0.55]
let barWidth: CGFloat = 38
let gap: CGFloat = 24
let maxBar: CGFloat = 150
let totalWidth = CGFloat(bars.count) * barWidth + CGFloat(bars.count - 1) * gap
let baseY = bottom + 74
let barGradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                             colors: [color(0xFF9F5A), color(0xFF5E8A), color(0x8B7BFF)] as CFArray,
                             locations: [0, 0.5, 1])!
for (index, level) in bars.enumerated() {
    let x = body.midX - totalWidth / 2 + CGFloat(index) * (barWidth + gap)
    let height = maxBar * level
    let rect = CGRect(x: x, y: baseY, width: barWidth, height: height)
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil))
    ctx.clip()
    ctx.drawLinearGradient(barGradient, start: CGPoint(x: rect.minX, y: baseY + maxBar),
                           end: CGPoint(x: rect.maxX, y: baseY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

// 5. 노치 아래에 떠 있는 하단 탭 메뉴(작은 검은 캡슐 + 점 세 개)
let menu = CGRect(x: body.midX - 120, y: bottom - 56 - 70, width: 240, height: 70)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.35))
ctx.addPath(CGPath(roundedRect: menu, cornerWidth: 35, cornerHeight: 35, transform: nil))
ctx.setFillColor(color(0x07070C, 0.92))
ctx.fillPath()
ctx.restoreGState()
for i in 0..<3 {
    let d: CGFloat = 22
    let x = menu.midX - 56 + CGFloat(i) * 56 - d / 2
    ctx.setFillColor(color(0xFFFFFF, i == 1 ? 0.9 : 0.35))
    ctx.fillEllipse(in: CGRect(x: x, y: menu.midY - d / 2, width: d, height: d))
}
ctx.restoreGState()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("saved \(output)")
