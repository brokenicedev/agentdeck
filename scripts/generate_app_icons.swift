#!/usr/bin/env swift
/// Regenerates `AppIcon.appiconset` from the suite master icon (`../icons/agentdeck-icon.png`).
///
/// Run from the agentDeck repo root:
///   swift scripts/generate_app_icons.swift
import AppKit
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let masterCandidates = [
    root.appendingPathComponent("../icons/agentdeck-icon.png"),
    root.appendingPathComponent("AgentDeck/Assets.xcassets/AppIcon.appiconset/icon_1024.png"),
]

guard let masterURL = masterCandidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
    fputs("Missing master icon (expected ../icons/agentdeck-icon.png)\n", stderr)
    exit(1)
}

let catalog = root.appendingPathComponent("AgentDeck/Assets.xcassets/AppIcon.appiconset")
let sizes: [Int] = [16, 32, 64, 128, 256, 512, 1024]

/// macOS applies its own squircle mask — fill the full 1024 canvas so the dock doesn’t show a light mat in the corners.
func flattenedMaster(from image: NSImage) -> NSImage {
    let size = NSSize(width: 1024, height: 1024)
    let result = NSImage(size: size)
    result.lockFocus()
    NSColor(red: 20 / 255, green: 21 / 255, blue: 25 / 255, alpha: 1).setFill()
    NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()
    image.draw(
        in: NSRect(origin: .zero, size: size),
        from: NSRect(origin: .zero, size: image.size),
        operation: .sourceOver,
        fraction: 1,
        respectFlipped: false,
        hints: nil
    )
    result.unlockFocus()
    return result
}

func pngData(from image: NSImage, pixelSize: Int) -> Data? {
    let size = NSSize(width: pixelSize, height: pixelSize)
    let scaled = NSImage(size: size)
    scaled.lockFocus()
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(
        in: NSRect(origin: .zero, size: size),
        from: NSRect(origin: .zero, size: image.size),
        operation: .sourceOver,
        fraction: 1,
        respectFlipped: false,
        hints: nil
    )
    scaled.unlockFocus()
    guard let tiff = scaled.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff) else { return nil }
    return rep.representation(using: .png, properties: [:])
}

try FileManager.default.createDirectory(at: catalog, withIntermediateDirectories: true)

guard let raw = NSImage(contentsOf: masterURL) else {
    fputs("Could not load \(masterURL.path)\n", stderr)
    exit(1)
}
let master = flattenedMaster(from: raw)

for side in sizes {
    let dest = catalog.appendingPathComponent("icon_\(side).png")
    guard let data = pngData(from: master, pixelSize: side) else {
        fputs("Failed to encode \(side)px icon\n", stderr)
        exit(1)
    }
    try data.write(to: dest)
    print("Wrote \(dest.lastPathComponent)")
}

let contents = """
{
  "images" : [
    {
      "filename" : "icon_16.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "16x16"
    },
    {
      "filename" : "icon_32.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "16x16"
    },
    {
      "filename" : "icon_32.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "32x32"
    },
    {
      "filename" : "icon_64.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "32x32"
    },
    {
      "filename" : "icon_128.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "128x128"
    },
    {
      "filename" : "icon_256.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "128x128"
    },
    {
      "filename" : "icon_256.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "256x256"
    },
    {
      "filename" : "icon_512.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "256x256"
    },
    {
      "filename" : "icon_512.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "512x512"
    },
    {
      "filename" : "icon_1024.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "512x512"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
"""
try contents.write(to: catalog.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
print("Updated AppIcon.appiconset/Contents.json")