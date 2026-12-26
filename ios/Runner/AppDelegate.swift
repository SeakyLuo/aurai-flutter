import Flutter
import CoreImage
import WebRTC
import flutter_webrtc
import UIKit
import MobileCoreServices

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    CameraOverlay().register(engineBridge.applicationRegistrar.messenger())
    let channel = FlutterMethodChannel(
      name: "com.haiskynology.aurai/platform",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "copyChatAttachment" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let arguments = call.arguments as! [String: Any]
      let mimeType = arguments["mimeType"] as! String
      let path = arguments["path"] as? String
      let bytes = arguments["bytes"] as? FlutterStandardTypedData
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let data = try path.map { try Data(contentsOf: URL(fileURLWithPath: $0)) } ?? bytes!.data
          let type = UTTypeCreatePreferredIdentifierForTag(
            kUTTagClassMIMEType, mimeType as CFString, kUTTypeData
          )?.takeRetainedValue() ?? kUTTypeData
          DispatchQueue.main.async {
            UIPasteboard.general.setItems([[type as String: data]], options: [.localOnly: true])
            result(nil)
          }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "copy_attachment", message: error.localizedDescription, details: nil))
          }
        }
      }
    }
  }
}

private final class CameraOverlay: NSObject, ExternalVideoProcessingDelegate {
  private let ci = CIContext()
  private let lock = NSLock()
  private var layer: CIImage?
  private var track: LocalVideoTrack?
  private var trackId: String?

  func register(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "aurai/camera_overlay", binaryMessenger: messenger)
    channel.setMethodCallHandler { [self] call, result in
      let args = call.arguments as! [String: Any]
      let id = args["track"] as! String
      guard call.method == "attach" || id == trackId else {
        result(nil)
        return
      }
      switch call.method {
      case "attach":
        guard let camera = FlutterWebRTCPlugin.sharedSingleton()?.localTracks?[id] as? LocalVideoTrack else {
          result(FlutterError(code: "camera", message: "Camera track unavailable", details: nil))
          return
        }
        track?.removeProcessing(self)
        layer = nil
        trackId = id
        track = camera
        camera.addProcessing(self)
      case "paint":
        let image = (args["rgba"] as? FlutterStandardTypedData).map { bytes in
          let width = args["width"] as! Int
          let height = args["height"] as! Int
          return CIImage(bitmapData: bytes.data, bytesPerRow: width * 4,
                         size: CGSize(width: width, height: height),
                         format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
        }
        lock.lock()
        layer = image
        lock.unlock()
      case "detach":
        track?.removeProcessing(self)
        track = nil
        trackId = nil
        lock.lock()
        layer = nil
        lock.unlock()
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      result(nil)
    }
  }

  func onFrame(_ frame: RTCVideoFrame) -> RTCVideoFrame {
    lock.lock()
    let current = layer
    lock.unlock()
    guard let current, let source = frame.buffer as? RTCCVPixelBuffer else { return frame }
    let camera = CIImage(cvPixelBuffer: source.pixelBuffer)
    let rotated: CIImage
    switch frame.rotation.rawValue {
    case 90: rotated = current.oriented(.left)
    case 180: rotated = current.oriented(.down)
    case 270: rotated = current.oriented(.right)
    default: rotated = current
    }
    let overlay = rotated.transformed(by: CGAffineTransform(
      scaleX: camera.extent.width / rotated.extent.width,
      y: camera.extent.height / rotated.extent.height))
    var output: CVPixelBuffer?
    let options = [kCVPixelBufferIOSurfacePropertiesKey: [:] as NSDictionary] as CFDictionary
    CVPixelBufferCreate(nil, Int(camera.extent.width), Int(camera.extent.height),
                        kCVPixelFormatType_32BGRA, options, &output)
    guard let output else { return frame }
    ci.render(overlay.composited(over: camera), to: output)
    return RTCVideoFrame(buffer: RTCCVPixelBuffer(pixelBuffer: output), rotation: frame.rotation,
                         timeStampNs: frame.timeStampNs)
  }
}
