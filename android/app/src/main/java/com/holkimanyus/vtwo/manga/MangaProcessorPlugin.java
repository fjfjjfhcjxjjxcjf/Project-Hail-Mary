package com.holkimanyus.vtwo.manga;
import androidx.annotation.NonNull;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import com.holkimanyus.vtwo.manga.processor.MangaImageProcessor;
import java.util.List;
import java.util.Map;

public class MangaProcessorPlugin implements FlutterPlugin {
    private MethodChannel channel;

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
        channel = new MethodChannel(binding.getBinaryMessenger(), "com.holkimanyus.vtwo.manga/processor");
        channel.setMethodCallHandler(new MethodChannel.MethodCallHandler() {
            @Override
            public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
                if (call.method.equals("processMangaPage")) {
                    String path = call.argument("path");
                    List<Map<String, Object>> blocks = call.argument("blocks");
                    if (path == null || blocks == null) {
                        result.error("INVALID_ARGS", "Missing path or blocks", null);
                        return;
                    }
                    new Thread(() -> {
                        String out = MangaImageProcessor.processMangaPage(path, blocks);
                        new android.os.Handler(android.os.Looper.getMainLooper()).post(() -> result.success(out));
                    }).start();
                } else {
                    result.notImplemented();
                }
            }
        });
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
    }
}
