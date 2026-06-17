import AppKit
import Foundation

// PNG의 alpha bbox로 콘텐츠 영역만 crop → 정사각형 캔버스에 작은 margin과 함께 재배치.
// usage: trim-icon.swift <input> <output> [margin=0.08] [size=1024]

let args = CommandLine.arguments
guard args.count >= 3 else {
    print("usage: trim-icon.swift <input> <output> [margin=0.08] [size=1024]")
    exit(1)
}

let inPath = args[1]
let outPath = args[2]
let margin = Double(args.count > 3 ? args[3] : "0.08") ?? 0.08
let finalSize = Int(args.count > 4 ? args[4] : "1024") ?? 1024

guard let image = NSImage(contentsOfFile: inPath),
      let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    print("load failed: \(inPath)"); exit(1)
}

let w = cg.width
let h = cg.height
let bytesPerRow = cg.bytesPerRow

guard cg.bitsPerPixel == 32,
      let provider = cg.dataProvider,
      let data = provider.data as Data? else {
    print("RGBA가 아님 (bpp=\(cg.bitsPerPixel))"); exit(1)
}

var minX = w, minY = h, maxX = -1, maxY = -1
data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
    let bytes = raw.bindMemory(to: UInt8.self)
    for y in 0..<h {
        for x in 0..<w {
            let alpha = bytes[y * bytesPerRow + x * 4 + 3]
            if alpha > 8 {
                if x < minX { minX = x }
                if y < minY { minY = y }
                if x > maxX { maxX = x }
                if y > maxY { maxY = y }
            }
        }
    }
}

guard maxX >= 0 else {
    print("불투명 픽셀 없음"); exit(1)
}

let cw = maxX - minX + 1
let ch = maxY - minY + 1

guard let cropped = cg.cropping(to: CGRect(x: minX, y: minY, width: cw, height: ch)) else {
    print("crop 실패"); exit(1)
}

guard let ctx = CGContext(
    data: nil,
    width: finalSize,
    height: finalSize,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    print("context 생성 실패"); exit(1)
}

ctx.interpolationQuality = .high
ctx.clear(CGRect(x: 0, y: 0, width: finalSize, height: finalSize))

let drawScale = 1.0 - margin * 2.0
let drawArea = Double(finalSize) * drawScale
let contentAspect = Double(cw) / Double(ch)
let dw: Double
let dh: Double
if contentAspect >= 1.0 {
    dw = drawArea
    dh = drawArea / contentAspect
} else {
    dh = drawArea
    dw = drawArea * contentAspect
}
let dx = (Double(finalSize) - dw) / 2.0
let dy = (Double(finalSize) - dh) / 2.0
ctx.draw(cropped, in: CGRect(x: dx, y: dy, width: dw, height: dh))

guard let final = ctx.makeImage() else { print("makeImage 실패"); exit(1) }
let bitmap = NSBitmapImageRep(cgImage: final)
guard let png = bitmap.representation(using: .png, properties: [:]) else {
    print("PNG 변환 실패"); exit(1)
}

do {
    try png.write(to: URL(fileURLWithPath: outPath))
    print("Trimmed: 콘텐츠 \(cw)×\(ch) → 정사각형 \(finalSize)×\(finalSize) (margin \(Int(margin * 100))%)")
} catch {
    print("저장 실패: \(error)"); exit(1)
}
