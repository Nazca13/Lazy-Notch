import AppKit
import CoreImage
import Foundation
import SwiftUI

final class ColorExtractor {
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private let workQueue = DispatchQueue(label: "com.lazynotch.colorextractor", qos: .userInitiated)
    private var cache: [String: AlbumPalette] = [:]
    private let lock = NSLock()

    func extractPalette(from data: Data?, cacheKey: String, completion: @escaping (AlbumPalette) -> Void) {
        lock.lock()
        if let cached = cache[cacheKey] {
            lock.unlock()
            DispatchQueue.main.async {
                completion(cached)
            }
            return
        }
        lock.unlock()

        guard let data = data, !data.isEmpty else {
            DispatchQueue.main.async {
                completion(.fallback)
            }
            return
        }

        workQueue.async { [weak self] in
            guard let self = self else { return }
            let palette = self.computePalette(from: data) ?? .fallback
            self.lock.lock()
            if self.cache.count > 48 {
                self.cache.removeAll()
            }
            self.cache[cacheKey] = palette
            self.lock.unlock()
            DispatchQueue.main.async {
                completion(palette)
            }
        }
    }

    private func computePalette(from data: Data) -> AlbumPalette? {
        guard let nsImage = NSImage(data: data),
              let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }

        let input = CIImage(cgImage: cgImage)
        let extent = input.extent
        guard extent.width > 0, extent.height > 0 else { return nil }

        // Downscale conceptually by sampling average and quadrant averages
        let averageColor = regionAverage(image: input, rect: extent) ?? NSColor.systemBlue
        let halfW = extent.width / 2
        let halfH = extent.height / 2

        let q1 = regionAverage(image: input, rect: CGRect(x: extent.minX, y: extent.minY + halfH, width: halfW, height: halfH))
        let q2 = regionAverage(image: input, rect: CGRect(x: extent.minX + halfW, y: extent.minY + halfH, width: halfW, height: halfH))
        let q3 = regionAverage(image: input, rect: CGRect(x: extent.minX, y: extent.minY, width: halfW, height: halfH))
        let q4 = regionAverage(image: input, rect: CGRect(x: extent.minX + halfW, y: extent.minY, width: halfW, height: halfH))

        let quadrants = [q1, q2, q3, q4].compactMap { $0 }
        let vibrantSecondary = quadrants.max(by: { saturation(of: $0) < saturation(of: $1) }) ?? averageColor
        let accentRaw = quadrants.first(where: { colorDistance($0, averageColor) > 0.18 }) ?? vibrantSecondary

        let boostedPrimary = boostForDarkSurface(averageColor)
        let boostedSecondary = boostForDarkSurface(vibrantSecondary)
        let boostedAccent = boostForDarkSurface(accentRaw)

        return AlbumPalette(
            primary: Color(nsColor: boostedPrimary),
            secondary: Color(nsColor: boostedSecondary),
            accent: Color(nsColor: boostedAccent)
        )
    }

    private func regionAverage(image: CIImage, rect: CGRect) -> NSColor? {
        guard let filter = CIFilter(name: "CIAreaAverage") else { return nil }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: rect), forKey: kCIInputExtentKey)

        guard let output = filter.outputImage else { return nil }
        var bitmap = [UInt8](repeating: 0, count: 4)
        ciContext.render(
            output,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )

        return NSColor(
            calibratedRed: CGFloat(bitmap[0]) / 255.0,
            green: CGFloat(bitmap[1]) / 255.0,
            blue: CGFloat(bitmap[2]) / 255.0,
            alpha: 1.0
        )
    }

    private func boostForDarkSurface(_ color: NSColor) -> NSColor {
        let converted = color.usingColorSpace(.deviceRGB) ?? color
        var hue: CGFloat = 0
        var sat: CGFloat = 0
        var bri: CGFloat = 0
        var alpha: CGFloat = 1
        converted.getHue(&hue, saturation: &sat, brightness: &bri, alpha: &alpha)

        let boostedSat = min(max(sat * 1.35, 0.35), 0.95)
        let boostedBri = min(max(bri, 0.52), 0.95)
        return NSColor(calibratedHue: hue, saturation: boostedSat, brightness: boostedBri, alpha: 1.0)
    }

    private func saturation(of color: NSColor) -> CGFloat {
        let converted = color.usingColorSpace(.deviceRGB) ?? color
        var hue: CGFloat = 0
        var sat: CGFloat = 0
        var bri: CGFloat = 0
        var alpha: CGFloat = 1
        converted.getHue(&hue, saturation: &sat, brightness: &bri, alpha: &alpha)
        return sat
    }

    private func colorDistance(_ a: NSColor, _ b: NSColor) -> CGFloat {
        let ca = a.usingColorSpace(.deviceRGB) ?? a
        let cb = b.usingColorSpace(.deviceRGB) ?? b
        let dr = ca.redComponent - cb.redComponent
        let dg = ca.greenComponent - cb.greenComponent
        let db = ca.blueComponent - cb.blueComponent
        return sqrt(dr * dr + dg * dg + db * db)
    }
}
