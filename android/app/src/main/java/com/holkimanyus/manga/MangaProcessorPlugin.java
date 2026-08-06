package com.holkimanyus.manga;

import android.content.Context;
import androidx.annotation.NonNull;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

import com.holkimanyus.manga.processor.MangaImageProcessor;

public class MangaProcessorPlugin implements FlutterPlugin {
    private MethodChannel channel;

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
        channel = new MethodChannel(binding.getBinaryMessenger(), "com.holkimanyus.manga/processor");
        channel.setMethodCallHandler(this::onMethodCall);
    }

    private void onMethodCall(MethodCall call, MethodChannel.Result result) {
        if (call.method.equals("inpaint")) {
            String path = call.argument("path");
            int[] box = call.argument("box");

            if (path == null || box == null) {
                result.error("INVALID_ARGS", "Missing path or box coordinates", null);
                return;
            }

            String outputPath = MangaImageProcessor.inpaintRegion(path, box);
            result.success(outputPath);
        } else {
            result.notImplemented();
        }
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
    }
}
