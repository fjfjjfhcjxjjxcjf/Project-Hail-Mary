package com.holkimanyus.manga.processor;
import android.graphics.*;
import android.text.*;
import java.io.*;
import java.util.*;

public class MangaImageProcessor {
    public static String processMangaPage(String path, List<Map<String, Object>> textBlocks) {
        if (path == null || textBlocks == null) return path;
        try {
            Bitmap original = BitmapFactory.decodeFile(path);
            if (original == null) return path;
            Bitmap mutable = original.copy(Bitmap.Config.ARGB_8888, true);
            original.recycle();
            Canvas canvas = new Canvas(mutable);

            for (Map<String, Object> block : textBlocks) {
                List<Integer> box = (List<Integer>) block.get("box");
                String text = (String) block.get("text");
                if (box == null || box.size() < 4 || text == null) continue;

                int x = Math.max(0, (Integer) box.get(0)), y = Math.max(0, (Integer) box.get(1));
                int w = Math.min(Math.max(1, (Integer) box.get(2)), mutable.getWidth() - x);
                int h = Math.min(Math.max(1, (Integer) box.get(3)), mutable.getHeight() - y);

                int bgColor = detectColor(mutable, x, y, w, h);
                Paint fillPaint = new Paint();
                fillPaint.setColor(bgColor);
                fillPaint.setStyle(Paint.Style.FILL);
                canvas.drawRect(x, y, x + w, y + h, fillPaint);

                TextPaint textPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
                textPaint.setColor(isDark(bgColor) ? Color.WHITE : Color.BLACK);

                int pad = (int) (Math.min(w, h) * 0.1);
                int tW = Math.max(10, w - (pad * 2)), tH = Math.max(10, h - (pad * 2));
                int fSize = 40;
                StaticLayout layout = null;
                
                while (fSize > 8) {
                    textPaint.setTextSize(fSize);
                    layout = StaticLayout.Builder.obtain(text, 0, text.length(), textPaint, tW)
                            .setAlignment(Layout.Alignment.ALIGN_CENTER).build();
                    if (layout.getHeight() <= tH) break;
                    fSize -= 2;
                }
                if (layout != null) {
                    canvas.save();
                    canvas.translate(x + pad, y + ((h - layout.getHeight()) / 2f));
                    layout.draw(canvas);
                    canvas.restore();
                }
            }
            String outPath = path.contains(".") ? path.substring(0, path.lastIndexOf('.')) + "_translated.png" : path + "_translated.png";
            FileOutputStream fos = new FileOutputStream(outPath);
            mutable.compress(Bitmap.CompressFormat.PNG, 100, fos);
            fos.flush(); fos.close(); mutable.recycle();
            return outPath;
        } catch (Exception e) { return path; }
    }

    private static int detectColor(Bitmap b, int x, int y, int w, int h) {
        int r = 0, g = 0, bl = 0, c = 0;
        for (int i = x; i < x + w; i += 5) {
            int p = b.getPixel(i, y);
            r += Color.red(p); g += Color.green(p); bl += Color.blue(p); c++;
        }
        return c == 0 ? Color.WHITE : Color.rgb(r/c, g/c, bl/c);
    }
    private static boolean isDark(int c) {
        return (1 - (0.299 * Color.red(c) + 0.587 * Color.green(c) + 0.114 * Color.blue(c)) / 255) >= 0.5;
    }
}
