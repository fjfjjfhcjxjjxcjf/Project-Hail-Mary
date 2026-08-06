import UIKit
import OpenCV

class MangaImageProcessor {
    /// Performs high-quality inpainting using OpenCV's Navier-Stokes algorithm
    /// - Parameters:
    ///   - path: Path to the source image
    ///   - box: [ymin, xmin, ymax, xmax] coordinates of the region to inpaint
    /// - Returns: Path to the processed image
    static func inpaint(path: String, box: [Int]) -> String {
        do {
            // 1. Load the image
            let image = try UIImage(contentsOfFile: path)
            guard let cgImage = image?.cgImage else { return path }
            let mat = try Mat(from: cgImage)

            // 2. Define the region to inpaint
            let roi = CGRect(
                x: box[1],
                y: box[0],
                width: box[3] - box[1],
                height: box[2] - box[0]
            )
            let mask = Mat.zeros(rows: mat.rows(), cols: mat.cols(), type: CvType.CV_8UC1)
            Imgproc.rectangle(mask, roi, Scalar(255), thickness: -1)

            // 3. Perform inpainting
            let dst = Mat()
            Photo.inpaint(src: mat, inpaintMask: mask, dst: dst, inpaintRadius: 3.0, flags: Photo.INPAINT_NS)

            // 4. Save the result
            let resultImage = try UIImage(from: dst)
            let outputPath = path.replacingOccurrences(of: ".jpg", with: "_cleaned.jpg")
            try resultImage.jpegData(compressionQuality: 0.9)?.write(to: URL(fileURLWithPath: outputPath))

            return outputPath
        } catch {
            print("Inpainting failed: \(error)")
            return path // Fallback to original
        }
    }
}
