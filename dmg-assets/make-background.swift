import AppKit
import Foundation

// 600x400 배경: 가운데 화살표 + 위쪽 안내 텍스트.
// create-dmg의 --window-size 600 400 / --icon 150 200 / --app-drop-link 450 200 좌표에 맞춤.

let size = NSSize(width: 600, height: 400)
let image = NSImage(size: size)
image.lockFocus()

// 배경 (밝은 회색)
NSColor(calibratedWhite: 0.97, alpha: 1.0).setFill()
NSRect(origin: .zero, size: size).fill()

// 안내 텍스트 (상단)
let title = "CatchIT을 Applications 폴더로 드래그하세요"
let titleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 16, weight: .medium),
    .foregroundColor: NSColor(calibratedWhite: 0.25, alpha: 1.0)
]
let titleSize = (title as NSString).size(withAttributes: titleAttrs)
(title as NSString).draw(
    at: NSPoint(x: (size.width - titleSize.width) / 2, y: 330),
    withAttributes: titleAttrs
)

// 화살표 (좌→우, 아이콘 사이 가운데).
// 아이콘 중심: app(150, 200), apps(450, 200) → 화살표 x: 240~360, y: 200
let arrowY: CGFloat = 200
let arrowStartX: CGFloat = 240
let arrowEndX: CGFloat = 360
let headSize: CGFloat = 16

NSColor(calibratedWhite: 0.55, alpha: 1.0).setStroke()

let shaft = NSBezierPath()
shaft.lineWidth = 4
shaft.lineCapStyle = .round
shaft.move(to: NSPoint(x: arrowStartX, y: arrowY))
shaft.line(to: NSPoint(x: arrowEndX, y: arrowY))
shaft.stroke()

let head = NSBezierPath()
head.lineWidth = 4
head.lineCapStyle = .round
head.lineJoinStyle = .round
head.move(to: NSPoint(x: arrowEndX - headSize, y: arrowY + headSize))
head.line(to: NSPoint(x: arrowEndX, y: arrowY))
head.line(to: NSPoint(x: arrowEndX - headSize, y: arrowY - headSize))
head.stroke()

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    print("PNG 생성 실패")
    exit(1)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "background.png")
do {
    try png.write(to: outputURL)
    print("Generated: \(outputURL.path)")
} catch {
    print("Write failed: \(error)")
    exit(1)
}
