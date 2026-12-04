//
//  UIImage+AverageColor.swift
//  lexo
//

import UIKit

extension UIImage {
    /// Returns the average color of the image by downscaling to a single pixel.
    var averageColor: UIColor? {
        guard let cgImage else { return nil }

        let width = 1
        let height = 1
        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: bitmapInfo
        ) else { return nil }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        guard let data = context.data else { return nil }

        let pixel = data.assumingMemoryBound(to: UInt8.self)
        // Byte order: BGRA (due to byteOrder32Little + premultipliedFirst → ARGB stored as BGRA)
        let b = CGFloat(pixel[0]) / 255.0
        let g = CGFloat(pixel[1]) / 255.0
        let r = CGFloat(pixel[2]) / 255.0
        let a = CGFloat(pixel[3]) / 255.0

        guard a > 0 else { return UIColor(red: r, green: g, blue: b, alpha: 1) }

        // Undo premultiplication
        return UIColor(red: r / a, green: g / a, blue: b / a, alpha: a)
    }
}
