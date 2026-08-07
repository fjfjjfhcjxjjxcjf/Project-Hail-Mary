package com.holkimanyus.manga.processor;
import org.opencv.core.*;
import org.opencv.imgproc.*;
import org.opencv.android.*;
import android.graphics.Bitmap;

public class MangaImageProcessor {
    public void process(Bitmap srcBitmap, Bitmap maskBitmap, Bitmap resultBitmap) {
        Mat src = new Mat();
        Utils.bitmapToMat(srcBitmap, src);
        Mat mask = new Mat();
        Utils.bitmapToMat(maskBitmap, mask);
        Mat dst = new Mat();
        Imgproc.inpaint(src, mask, dst, 3.0, Imgproc.INPAINT_NS);
        Utils.matToBitmap(dst, resultBitmap);
    }
}
