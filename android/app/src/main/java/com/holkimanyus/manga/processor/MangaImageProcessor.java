package com.holkimanyus.manga.processor;

import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.util.Log;

import org.opencv.android.Utils;
import org.opencv.core.Core;
import org.opencv.core.CvType;
import org.opencv.core.Mat;
import org.opencv.core.Rect;
import org.opencv.imgproc.Imgproc;

import java.io.FileOutputStream;

public class MangaImageProcessor {
    private static final String TAG = "MangaImageProcessor";

    /// Performs high-quality inpainting using OpenCV's Navier-Stokes algorithm
    /// @param imagePath Path to the source image
    /// @param box [ymin, xmin, ymax, xmax] coordinates of the region to inpaint
    /// @return Path to the processed image
    public static String inpaintRegion(String imagePath, int[] box) {
        try {
            // 1. Load the image
            Bitmap bitmap = BitmapFactory.decodeFile(imagePath);
            Mat src = new Mat(bitmap.getHeight(), bitmap.getWidth(), CvType.CV_8UC3);
            Utils.bitmapToMat(bitmap, src);

            // 2. Define the region to inpaint
            Rect roi = new Rect(box[1], box[0], box[3] - box[1], box[2] - box[0]);
            Mat mask = new Mat(src.size(), CvType.CV_8UC1, Core.SCALAR_0);
            Imgproc.rectangle(mask, roi.tl(), roi.br(), Core.SCALAR_255, -1);

            // 3. Perform inpainting
            Mat dst = new Mat();
            Imgproc.inpaint(src, mask, dst, 3.0, Imgproc.INPAINT_NS);

            // 4. Save the result
            Bitmap resultBitmap = Bitmap.createBitmap(dst.cols(), dst.rows(), Bitmap.Config.ARGB_8888);
            Utils.matToBitmap(dst, resultBitmap);

            String outputPath = imagePath.replace(".jpg", "_cleaned.jpg");
            FileOutputStream out = new FileOutputStream(outputPath);
            resultBitmap.compress(Bitmap.CompressFormat.JPEG, 90, out);
            out.close();

            return outputPath;
        } catch (Exception e) {
            Log.e(TAG, "Inpainting failed", e);
            return imagePath; // Fallback to original
        }
    }
}
