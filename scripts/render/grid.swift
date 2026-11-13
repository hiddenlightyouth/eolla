// 피그마와 문서용 그림 도구. 사용법은 docs/pet-development.md "그림 도구" 절.
import AppKit
// 인자: 출력, 열 수, "파일=이름" 여러 개. 300 칸, 밝은 바탕, 아래에 이름.
let a = CommandLine.arguments, cols = Int(a[2])!
let items = Array(a.dropFirst(3)).map { s -> (String, String) in let p = s.components(separatedBy: "="); return (p[0], p.count > 1 ? p[1] : "") }
let c: CGFloat = 300, rows = (items.count + cols - 1) / cols
let img = NSImage(size: NSSize(width: c * CGFloat(cols), height: c * CGFloat(rows))); img.lockFocus()
NSColor(srgbRed: 0.965, green: 0.969, blue: 0.976, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: c * CGFloat(cols), height: c * CGFloat(rows)).fill()
for (i, (f, label)) in items.enumerated() {
  let x = CGFloat(i % cols) * c, y = CGFloat(rows - 1 - i / cols) * c
  NSImage(contentsOfFile: f)?.draw(in: NSRect(x: x, y: y + 24, width: c, height: c - 24))
  (label as NSString).draw(at: NSPoint(x: x + 10, y: y + 4), withAttributes: [.foregroundColor: NSColor(white: 0.35, alpha: 1), .font: NSFont.systemFont(ofSize: 18)])
}
img.unlockFocus()
try! NSBitmapImageRep(data: img.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[1]))
