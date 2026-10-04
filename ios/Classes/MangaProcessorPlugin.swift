import Flutter
import UIKit
import OpenCV

public class MangaProcessorPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "com.holkimanyus.v2.manga/processor", binaryMessenger: registrar.messenger())
    let instance = MangaProcessorPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "inpaint" {
      let args = call.arguments as? [String: Any]
      let path = args?["path"] as? String ?? ""
      let box = args?["box"] as? [Int] ?? [0, 0, 0, 0]
      
      let outputPath = MangaImageProcessor.inpaint(path: path, box: box)
      result(outputPath)
    } else {
      result(FlutterMethodNotImplemented)
    }
  }
}
