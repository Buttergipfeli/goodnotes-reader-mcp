import AppKit
import ImageIO

struct PageRenderer {
    static let maxImageDimension: CGFloat = 1568
    private static let minVisibleLength: CGFloat = 1

    let pageSize: CGSize
    let background: CGPDFPage?
    let elements: [PageElement]
    let images: [String: InsertedImage]

    func image(of region: CGRect?) -> CGImage? {
        let page = CGRect(origin: .zero, size: pageSize)
        let requested = region ?? page
        guard [requested.minX, requested.minY, requested.maxX, requested.maxY].allSatisfy(\.isFinite) else { return nil }
        let visible = requested.intersection(page)
        guard visible.width >= Self.minVisibleLength, visible.height >= Self.minVisibleLength, let context = context(showing: visible) else { return nil }
        drawBackground(in: context)

        let paper = elements.contains(where: \.isEraser) ? self.context(showing: visible) : nil
        paper.map(drawBackground)
        var paperImage = paper?.makeImage()
        for element in elements {
            if case .eraser(let geometry) = element.content {
                paperImage = paperImage ?? paper?.makeImage()
                if let paperImage { erase(geometry, revealing: paperImage, in: context) }
                continue
            }
            draw(element, in: context)
            guard let paper, !element.isInk else { continue }
            draw(element, in: paper)
            paperImage = nil
        }
        return context.makeImage()
    }

    private func context(showing visible: CGRect) -> CGContext? {
        let scale = Self.maxImageDimension / max(visible.width, visible.height)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil,
            width: max(1, Int((visible.width * scale).rounded())),
            height: max(1, Int((visible.height * scale).rounded())),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        context.translateBy(x: 0, y: CGFloat(context.height))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -visible.minX, y: -visible.minY)
        return context
    }

    private func drawBackground(in context: CGContext) {
        let frame = CGRect(origin: .zero, size: pageSize)
        context.setFillColor(.white)
        context.fill(frame)
        if let background { context.drawPDF(background, in: frame) }
    }

    private func draw(_ element: PageElement, in context: CGContext) {
        context.saveGState()
        context.translateBy(x: element.offset.x, y: element.offset.y)
        draw(element.content, in: context)
        context.restoreGState()
    }

    private func erase(_ geometry: StrokeGeometry, revealing paper: CGImage, in context: CGContext) {
        context.saveGState()
        context.addPath(geometry.outline)
        context.clip()
        context.concatenate(context.ctm.inverted())
        context.draw(paper, in: CGRect(x: 0, y: 0, width: paper.width, height: paper.height))
        context.restoreGState()
    }

    private func draw(_ content: PageElement.Content, in context: CGContext) {
        switch content {
        case .stroke(let geometry, let color, let isHighlighter):
            draw(geometry, color: color, isHighlighter: isHighlighter, in: context)
        case .eraser:
            break
        case .fill(let path, let color):
            context.addPath(path)
            context.setFillColor(color)
            context.fillPath()
        case .image(let attachmentId, let frame):
            drawImage(attachmentId, frame: frame, in: context)
        case .text(let box):
            box.draw(in: context)
        }
    }

    private func draw(_ geometry: StrokeGeometry, color: CGColor, isHighlighter: Bool, in context: CGContext) {
        let opaque = color.copy(alpha: 1) ?? color
        context.setFillColor(opaque)
        context.setStrokeColor(opaque)
        context.setAlpha(color.alpha * geometry.opacity)
        if isHighlighter { context.setBlendMode(.multiply) }
        let isMixed = !geometry.outline.isEmpty && !geometry.line.isEmpty
        if isMixed { context.beginTransparencyLayer(auxiliaryInfo: nil) }
        context.addPath(geometry.outline)
        context.fillPath()
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setLineWidth(geometry.width)
        if geometry.dash.contains(where: { $0 > 0 }), geometry.dash.allSatisfy({ $0 >= 0 }) {
            context.setLineDash(phase: 0, lengths: geometry.dash)
        }
        context.addPath(geometry.line)
        context.strokePath()
        if isMixed { context.endTransparencyLayer() }
    }

    private func drawImage(_ attachmentId: String, frame: PageElement.RotatedFrame, in context: CGContext) {
        context.concatenate(frame.transform)
        switch images[attachmentId] {
        case .bitmap(let image):
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: frame.bounds)
        case .pdf(let page):
            context.drawPDF(page, in: frame.bounds)
        case nil:
            break
        }
    }
}

enum InsertedImage {
    case bitmap(CGImage)
    case pdf(CGPDFPage)

    private static let maxSourcePixels = 120_000_000
    private static let maxSide = 4096.0

    init?(contentsOf url: URL, maxPixels: Double) {
        if let image = Self.bitmap(at: url, maxSide: min(maxPixels.squareRoot(), Self.maxSide)) {
            self = .bitmap(image)
        } else if let page = CGPDFDocument(url as CFURL)?.page(at: 1) {
            self = .pdf(page)
        } else {
            return nil
        }
    }

    private static func bitmap(at url: URL, maxSide: Double) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetType(source) != "com.adobe.pdf" as CFString,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Double, let height = properties[kCGImagePropertyPixelHeight] as? Double,
              width * height <= Double(maxSourcePixels) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
        ] as CFDictionary)
    }
}

private extension CGContext {
    func drawPDF(_ page: CGPDFPage, in frame: CGRect) {
        let box = page.getBoxRect(.cropBox)
        let isSideways = page.rotationAngle % 180 != 0
        let size = isSideways ? CGSize(width: box.height, height: box.width) : box.size
        guard size.width > 0, size.height > 0 else { return }
        saveGState()
        translateBy(x: frame.minX, y: frame.maxY)
        scaleBy(x: frame.width / size.width, y: -frame.height / size.height)
        concatenate(page.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: size), rotate: 0, preserveAspectRatio: true))
        clip(to: box)
        drawPDFPage(page)
        restoreGState()
    }
}
