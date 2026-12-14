import AppKit
// crop-top.swift IN OUT HEIGHT: keeps the top HEIGHT pixel rows of IN (drops the logo's wordmark).
let a = CommandLine.arguments
let src = NSImage(contentsOfFile: a[1])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let top = src.cropping(to: CGRect(x: 0, y: 0, width: src.width, height: Int(a[3])!))!
try! NSBitmapImageRep(cgImage: top).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
