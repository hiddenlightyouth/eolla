// 피그마와 문서용 그림 도구. 사용법은 docs/pet-development.md "그림 도구" 절.
import AppKit
// 인자: 출력, 높이, 파일들. 같은 높이로 맞춰 가로로 20픽셀 간격으로 붙인다.
let a = CommandLine.arguments, h = CGFloat(Double(a[2])!), gap: CGFloat = 20
let imgs = a.dropFirst(3).compactMap { NSImage(contentsOfFile: $0) }
let ws = imgs.map { h * $0.size.width / $0.size.height }
let W = ws.reduce(0, +) + gap * CGFloat(imgs.count + 1), H = h + gap * 2
let out = NSImage(size: NSSize(width: W, height: H)); out.lockFocus()
NSColor(white: 0.3, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()
var x = gap
for (i, im) in imgs.enumerated() { im.draw(in: NSRect(x: x, y: gap, width: ws[i], height: h)); x += ws[i] + gap }
out.unlockFocus()
let rep = NSBitmapImageRep(data: out.tiffRepresentation!)!
let path = a[1]
if path.hasSuffix(".jpg") { try! rep.representation(using: .jpeg, properties: [.compressionFactor: 0.88])!.write(to: URL(fileURLWithPath: path)) }
else { try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path)) }
