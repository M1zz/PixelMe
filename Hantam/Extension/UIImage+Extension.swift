//
//  UIImage+Extension.swift
//  Hantam
//
//  Created by hyunho lee on 2023/06/01.
//

import UIKit
import CoreImage

// MARK: - Pixelate
extension CIImage {
    /// 한 변이 `cell` 인 칸으로 픽셀화한다. 크기는 그대로다.
    /// 칸은 왼쪽 아래 모서리에서 시작하고(기준점을 칸 가운데로 주면 반 칸 밀린다), 가장자리 칸에는 그림 밖의
    /// 투명한 곳이 섞이지 않는다 — 둘 중 하나라도 어긋나면 둘레에 사진에 없던 회색 테두리가 선다.
    func pixellated(cell: CGFloat) -> CIImage {
        clampedToExtent()
            .applyingFilter("CIPixellate", parameters: [
                kCIInputScaleKey: cell,
                kCIInputCenterKey: CIVector(x: extent.minX, y: extent.minY)
            ])
            .cropped(to: extent)
    }
}

// MARK: - Crop the image to a square even if the user select a rectangular image
extension UIImage {
    var crop: UIImage? {
        guard let cgImage else { return nil }
        let refWidth = CGFloat(cgImage.width)
        let refHeight = CGFloat(cgImage.height)
        let cropSize = refWidth > refHeight ? refHeight : refWidth
        let x = (refWidth - cropSize) / 2.0
        let y = (refHeight - cropSize) / 2.0
        let cropRect = CGRect(x: x, y: y, width: cropSize, height: cropSize)
        guard let imageRef = cgImage.cropping(to: cropRect) else { return nil }
        return UIImage(cgImage: imageRef, scale: 0.0, orientation: self.imageOrientation)
    }
    
    /// Crop any transparent pixels after applying any filters
    func cropTransparentPixels() -> UIImage {
        guard let cgImageObject = cgImage else { return self }
        guard let width = cgImage?.width, let height = cgImage?.height else { return self }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bytesPerPixel = 4
        let bytesPerRow = bytesPerPixel * width
        let bitsPerComponent = 8
        let bitmapInfo: UInt32 = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: bitsPerComponent, bytesPerRow: bytesPerRow, space: colorSpace, bitmapInfo: bitmapInfo),
              let ptr = context.data?.assumingMemoryBound(to: UInt8.self) else { return self }
        context.draw(cgImageObject, in: CGRect(x: 0, y: 0, width: width, height: height))
        
        var minX = width
        var minY = height
        var maxX: Int = 0
        var maxY: Int = 0
        
        for x in 1..<width {
            for y in 1..<height {
                let i = bytesPerRow * Int(y) + bytesPerPixel * Int(x)
                let a = CGFloat(ptr[i + 3]) / 255.0
                if a > 0 {
                    if (x < minX) { minX = x }
                    if (x > maxX) { maxX = x }
                    if (y < minY) { minY = y }
                    if (y > maxY) { maxY = y }
                }
            }
        }
        
        let rect = CGRect(x: CGFloat(minX),y: CGFloat(minY), width: CGFloat(maxX-minX), height: CGFloat(maxY-minY))
        let imageScale = scale
        guard let croppedImage = cgImageObject.cropping(to: rect) else { return self }
        return UIImage(cgImage: croppedImage, scale: imageScale, orientation: imageOrientation)
    }
}
