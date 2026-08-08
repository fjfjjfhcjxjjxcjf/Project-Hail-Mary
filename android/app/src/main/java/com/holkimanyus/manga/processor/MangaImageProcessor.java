package com.holkimanyus.manga.processor;

import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Rect;

import java.io.File;
import java.io.FileOutputStream;

/**
 * Pure-Java fallback inpainting (white fill of the target box).
 * Avoids hard dependency on OpenCV AAR so CI/debug builds always compile.
 * Production can later swap this for a real OpenCV native implementation.
 */
public class MangaImageProcessor {
    public static String inpaintRegion(String path, int[] box) {
        if (path == null || box == null || box.length < 4) {
            return path;
        }

        try {
            Bitmap original = BitmapFactory.decodeFile(path);
            if (original == null) {
                return path;
            }

            Bitmap mutable = original.copy(Bitmap.Config.ARGB_8888, true);
            original.recycle();

            int x = Math.max(0, box[0]);
            int y = Math.max(0, box[1]);
            int w = Math.max(1, box[2]);
            int h = Math.max(1, box[3]);

            // Clamp to image bounds
            if (x >= mutable.getWidth() || y >= mutable.getHeight()) {
                return path;
            }
            w = Math.min(w, mutable.getWidth() - x);
            h = Math.min(h, mutable.getHeight() - y);

            Canvas canvas = new Canvas(mutable);
            Paint paint = new Paint();
            paint.setColor(Color.WHITE);
            paint.setStyle(Paint.Style.FILL);
            canvas.drawRect(new Rect(x, y, x + w, y + h), paint);

            File outFile = new File(path);
            String outPath = path;
            // Write next to original with suffix so caller can load result
            if (path.contains(".")) {
                int dot = path.lastIndexOf('.');
                outPath = path.substring(0, dot) + "_inpainted" + path.substring(dot);
            } else {
                outPath = path + "_inpainted.png";
            }
            outFile = new File(outPath);

            FileOutputStream fos = new FileOutputStream(outFile);
            mutable.compress(Bitmap.CompressFormat.PNG, 100, fos);
            fos.flush();
            fos.close();
            mutable.recycle();

            return outPath;
        } catch (Exception e) {
            e.printStackTrace();
            return path;
        }
    }
}
