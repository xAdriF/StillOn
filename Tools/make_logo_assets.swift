#!/usr/bin/env swift
//
// Builds StillOn's asset catalog from the brand artwork:
//
//   ~/Downloads/Icono infinito neón con rayos de actividad.png     (square icon)
//   ~/Downloads/Logotipo de StillOn con fondo transparente.png      (wordmark)
//
// Run from the repository root:
//
//   swift Tools/make_logo_assets.swift
//
// The icon is re-laid out on the macOS 1024 grid (824 pt tile, 100 pt margins)
// and the wordmark gets a generated light-on-dark variant so it stays readable
// in Dark Mode.

import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assets = root.appendingPathComponent("StillOn/Resources/Assets.xcassets")
let iconSet = assets.appendingPathComponent("AppIcon.appiconset")
let markSet = assets.appendingPathComponent("AppMark.imageset")
let wordmarkSet = assets.appendingPathComponent("Wordmark.imageset")
let menuBarSet = assets.appendingPathComponent("MenuBarLogo.imageset")
let accentSet = assets.appendingPathComponent("AccentColor.colorset")

let brand = root.appendingPathComponent("Design/brand")
let iconSource = brand.appendingPathComponent("app-icon.png")
let wordmarkSource = brand.appendingPathComponent("wordmark.png")
let menuBarSource = brand.appendingPathComponent("menubar-symbol.png")

// MARK: - Pixel helpers

struct Bitmap {
    var width: Int
    var height: Int
    var pixels: [UInt8]   // RGBA, premultiplied last

    init(width: Int, height: Int, pixels: [UInt8]) {
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    init?(url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        width = image.width
        height = image.height
        pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(data: &pixels, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else {
            return nil
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    }

    func alpha(x: Int, y: Int) -> UInt8 { pixels[(y * width + x) * 4 + 3] }

    func makeImage() -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: height,
                       bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true,
                       intent: .defaultIntent)
    }

    /// Bounding box of pixels with alpha above `threshold` (0–255).
    func alphaBounds(threshold: UInt8) -> CGRect? {
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            for x in 0..<width where alpha(x: x, y: y) > threshold {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }
}

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "StillOnAssets", code: 1)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw NSError(domain: "StillOnAssets", code: 2)
    }
}

func render(size: Int, draw: (CGContext) -> Void) -> CGImage {
    let context = CGContext(data: nil, width: size, height: size,
                            bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    draw(context)
    return context.makeImage()!
}

// MARK: - Icon

guard let iconBitmap = Bitmap(url: iconSource) else {
    fatalError("Cannot read \(iconSource.path)")
}
guard let tileBounds = iconBitmap.alphaBounds(threshold: 230),
      let tileImage = iconBitmap.makeImage()?.cropping(to: tileBounds) else {
    fatalError("Cannot crop the icon")
}

print("icon: \(iconBitmap.width)x\(iconBitmap.height), tile \(Int(tileBounds.width))x\(Int(tileBounds.height)) at (\(Int(tileBounds.minX)),\(Int(tileBounds.minY)))")

/// Full macOS icon: 824 pt tile centred on a 1024 canvas.
func appIcon(size: Int) -> CGImage {
    render(size: size) { context in
        let scale = CGFloat(size) / 1024
        let tile = CGRect(x: 100 * scale, y: 100 * scale, width: 824 * scale, height: 824 * scale)
        context.draw(tileImage, in: tile)
    }
}

let entries: [(name: String, pixels: Int, spec: String, scale: Int)] = [
    ("icon_16x16.png", 16, "16x16", 1),
    ("icon_16x16@2x.png", 32, "16x16", 2),
    ("icon_32x32.png", 32, "32x32", 1),
    ("icon_32x32@2x.png", 64, "32x32", 2),
    ("icon_128x128.png", 128, "128x128", 1),
    ("icon_128x128@2x.png", 256, "128x128", 2),
    ("icon_256x256.png", 256, "256x256", 1),
    ("icon_256x256@2x.png", 512, "256x256", 2),
    ("icon_512x512.png", 512, "512x512", 1),
    ("icon_512x512@2x.png", 1024, "512x512", 2)
]

for directory in [assets, iconSet, markSet, wordmarkSet, menuBarSet, accentSet] {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
}

for entry in entries {
    try writePNG(appIcon(size: entry.pixels), to: iconSet.appendingPathComponent(entry.name))
}

var iconJSON = "{\n  \"images\" : [\n"
for (index, entry) in entries.enumerated() {
    iconJSON += """
        {
          "filename" : "\(entry.name)",
          "idiom" : "mac",
          "scale" : "\(entry.scale)x",
          "size" : "\(entry.spec)"
        }\(index == entries.count - 1 ? "" : ",")\n
    """
}
iconJSON += "  ],\n  \"info\" : { \"author\" : \"xcode\", \"version\" : 1 }\n}\n"
try iconJSON.write(to: iconSet.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

// In-app mark: the tile itself, no extra padding.
try writePNG(render(size: 256) { $0.draw(tileImage, in: CGRect(x: 0, y: 0, width: 256, height: 256)) },
             to: markSet.appendingPathComponent("mark.png"))
try writePNG(render(size: 512) { $0.draw(tileImage, in: CGRect(x: 0, y: 0, width: 512, height: 512)) },
             to: markSet.appendingPathComponent("mark@2x.png"))
try """
{
  "images" : [
    { "filename" : "mark.png", "idiom" : "universal", "scale" : "1x" },
    { "filename" : "mark@2x.png", "idiom" : "universal", "scale" : "2x" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
""".write(to: markSet.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

// MARK: - Wordmark

guard var wordmark = Bitmap(url: wordmarkSource) else {
    fatalError("Cannot read \(wordmarkSource.path)")
}
guard let wordmarkBounds = wordmark.alphaBounds(threshold: 8) else {
    fatalError("Wordmark is empty")
}
print("wordmark: \(wordmark.width)x\(wordmark.height), bounds \(wordmarkBounds)")

let croppedWordmark = wordmark.makeImage()!.cropping(to: wordmarkBounds)!
let wordmarkWidth = croppedWordmark.width
let wordmarkHeight = croppedWordmark.height

// Find the gap between the icon and the text in *cropped* coordinates, so the
// dark variant only recolours the letters and leaves the icon untouched.
let croppedBitmap = croppedWordmarkBitmap(wordmark: croppedWordmark)
var textThreshold = croppedWordmark.width / 3
var emptyRunStart: Int? = nil
for x in 0..<croppedWordmark.width {
    var columnHasAlpha = false
    for y in 0..<croppedWordmark.height where croppedBitmap.alpha(x: x, y: y) > 20 {
        columnHasAlpha = true
        break
    }
    if columnHasAlpha {
        emptyRunStart = nil
    } else {
        if emptyRunStart == nil { emptyRunStart = x }
        if x - (emptyRunStart ?? x) >= 8, x > croppedWordmark.width / 6 {
            textThreshold = x + 1
            break
        }
    }
}
print("wordmark text starts at cropped column \(textThreshold)")

/// Recolour neutral (black) pixels to white after `thresholdX`, preserving alpha.
func lightOnDarkVariant(_ bitmap: Bitmap, thresholdX: Int) -> Bitmap {
    var result = bitmap
    for y in 0..<result.height {
        for x in thresholdX..<result.width {
            let index = (y * result.width + x) * 4
            let r = Int(result.pixels[index])
            let g = Int(result.pixels[index + 1])
            let b = Int(result.pixels[index + 2])
            let maxC = max(r, g, b)
            let minC = min(r, g, b)
            let isNeutral = (maxC - minC) < 26
            let isDark = maxC < 150
            if isNeutral, isDark {
                // Premultiplied white: RGB must not exceed alpha, otherwise
                // anti-aliased edges glow.
                let alpha = result.pixels[index + 3]
                result.pixels[index] = alpha
                result.pixels[index + 1] = alpha
                result.pixels[index + 2] = alpha
            }
        }
    }
    return result
}

let dark = lightOnDarkVariant(croppedBitmap, thresholdX: textThreshold)
guard let darkImage = dark.makeImage() else { fatalError("Cannot render dark wordmark") }

func croppedWordmarkBitmap(wordmark: CGImage) -> Bitmap {
    var pixels = [UInt8](repeating: 0, count: wordmark.width * wordmark.height * 4)
    let context = CGContext(data: &pixels, width: wordmark.width, height: wordmark.height,
                            bitsPerComponent: 8, bytesPerRow: wordmark.width * 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
    context.draw(wordmark, in: CGRect(x: 0, y: 0, width: wordmark.width, height: wordmark.height))
    return Bitmap(width: wordmark.width, height: wordmark.height, pixels: pixels)
}

// Export at 1x and 2x.
let baseWidth = wordmarkWidth
let baseHeight = wordmarkHeight
func scaled(_ image: CGImage, width: Int) -> CGImage {
    let height = Int((Double(image.height) / Double(image.width)) * Double(width))
    let context = CGContext(data: nil, width: width, height: height,
                            bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()!
}

try writePNG(croppedWordmark, to: wordmarkSet.appendingPathComponent("wordmark.png"))
try writePNG(scaled(croppedWordmark, width: baseWidth * 2), to: wordmarkSet.appendingPathComponent("wordmark@2x.png"))
try writePNG(darkImage, to: wordmarkSet.appendingPathComponent("wordmark-dark.png"))
try writePNG(scaled(darkImage, width: baseWidth * 2), to: wordmarkSet.appendingPathComponent("wordmark-dark@2x.png"))

try """
{
  "images" : [
    { "filename" : "wordmark.png", "idiom" : "universal", "scale" : "1x" },
    { "filename" : "wordmark@2x.png", "idiom" : "universal", "scale" : "2x" },
    {
      "appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ],
      "filename" : "wordmark-dark.png", "idiom" : "universal", "scale" : "1x"
    },
    {
      "appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ],
      "filename" : "wordmark-dark@2x.png", "idiom" : "universal", "scale" : "2x"
    }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
""".write(to: wordmarkSet.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

print("wordmark size: \(baseWidth)x\(baseHeight)")
// MARK: - Menu bar symbol
//
// The brand mark is a solid white infinity. macOS needs a template image, so
// we crop it, threshold the alpha into a crisp mask, and let the factory draw it
// at the optical size of the menu bar.

guard var menuBitmap = Bitmap(url: menuBarSource) else {
    fatalError("Cannot read \(menuBarSource.path)")
}
guard let menuBounds = menuBitmap.alphaBounds(threshold: 100),
      let menuCropped = menuBitmap.makeImage()?.cropping(to: menuBounds) else {
    fatalError("Menu bar symbol is empty")
}
var menuMask = croppedWordmarkBitmap(wordmark: menuCropped)
for index in stride(from: 0, to: menuMask.pixels.count, by: 4) {
    let solid: UInt8 = menuMask.pixels[index + 3] >= 128 ? 255 : 0
    // Premultiplied black: template rendering only uses alpha.
    menuMask.pixels[index] = 0
    menuMask.pixels[index + 1] = 0
    menuMask.pixels[index + 2] = 0
    menuMask.pixels[index + 3] = solid
}
guard let menuMaskImage = menuMask.makeImage() else { fatalError("Cannot build menu bar mask") }

func menuBarMask(width: Int) -> CGImage {
    let height = max(1, Int((Double(width) * Double(menuMask.height) / Double(menuMask.width)).rounded()))
    let context = CGContext(data: nil, width: width, height: height,
                            bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    context.draw(menuMaskImage, in: CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()!
}

try writePNG(menuBarMask(width: 64), to: menuBarSet.appendingPathComponent("menubar-logo.png"))
try writePNG(menuBarMask(width: 128), to: menuBarSet.appendingPathComponent("menubar-logo@2x.png"))
try """
{
  "images" : [
    { "filename" : "menubar-logo.png", "idiom" : "universal", "scale" : "1x" },
    { "filename" : "menubar-logo@2x.png", "idiom" : "universal", "scale" : "2x" }
  ],
  "properties" : { "template-rendering-intent" : "template" },
  "info" : { "author" : "xcode", "version" : 1 }
}
""".write(to: menuBarSet.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

print("menu bar mask: \(menuMask.width)x\(menuMask.height) cropped")

print("Assets written to \(assets.path)")
