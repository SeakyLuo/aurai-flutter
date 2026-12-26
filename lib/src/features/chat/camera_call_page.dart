import 'thinking_indicator.dart';
import '../../domain/agent_models.dart' show AgentMessage;
import '../../domain/ai_profile.dart';
import 'glass_surface.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../app/glass_notice.dart';
import '../../domain/model_provider.dart';
import 'chat_controller.dart';
import 'member_avatar.dart';
import '../../domain/message_sender.dart';
import 'call_history.dart';
import 'call_model_choice.dart';
import 'vision_call.dart';
import 'live_call.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'call_session.dart';
import 'call_phone.dart';
import '../../platform/aurai_platform.dart';
import 'call_tiger.dart';
import 'call_microphone.dart';
import 'native_audio_call.dart';
import 'parallel_voice.dart';
import 'parallel_voice_setting.dart';
import 'ai_speech_page.dart';
import '../../providers/model_purpose_catalog.dart';

import 'vision_tracking.dart';
import 'call_canvas.dart';
part 'camera_call_controls.dart';
part 'call_bar.dart';
part 'call_phone_controls.dart';
part 'live_video_controls.dart';
part 'live_canvas_stream.dart';
part 'call_video_window.dart';
part 'call_camera_zoom.dart';

class CameraCallPage extends StatefulWidget {
  CameraCallPage._(this.controller, this.profile, this.helper, this.entry)
    : origin = controller.activeConversation,
      contact = controller.activeAi!,
      super(key: _key);
  final Conversation origin;
  final AiProfile contact;
  final OverlayEntry entry;
  static final _key = GlobalKey<_CallState>();
  static bool _showing = false;
  static Future<bool> sendText(Conversation target, String text) async {
    final state = _key.currentState;
    if (state == null || state.origin.id != target.id) return false;
    if (state.started == null) throw StateError('请等待通话接通');
    final controller = state.widget.controller;
    await state.call!.type(text);
    await controller.appendCallMessage(
      target,
      MessageSender.localUser,
      text,
      typed: true,
    );
    return true;
  }

  final ChatController controller;
  final ModelConfig profile;
  final ModelConfig? helper;

  static bool resumeExisting(String senderId) {
    if (!_showing) return false;
    final state = _key.currentState;
    if (state?.contact.sender.id == senderId) {
      state!.expand();
    } else {
      AppToasts.show(
        const SnackBar(content: Text('请先结束当前通话')),
        kind: ToastKind.warning,
      );
    }
    return true;
  }

  static Future<void> open(
    BuildContext context,
    ChatController controller,
  ) async {
    if (_showing) {
      _key.currentState?.expand();
      return;
    }
    var profile = realtimeConfig(controller.modelSettings);
    if (profile == null) {
      await chooseCallModel(context, controller, fromCall: true);
      return;
    }
    ModelConfig? helper;
    try {
      if (supportsCallHelper(profile)) {
        final selected = await callHelperSelection(profile);
        if (!context.mounted) return;
        if (selected != null || requiresCallHelper(profile)) {
          helper = await resolveCallHelper(
            context,
            controller,
            profile,
            selected,
          );
          if (helper == null) return;
          // Live carries the microphone track and delegates to the selected reasoning model.
          if (usesNativeAudio(profile, profile.model) &&
              isLiveModel(helper.apiModel)) {
            final backend = profile;
            profile = helper;
            helper = backend;
          }
        }
      }
    } on Object {
      AppToasts.show(
        const SnackBar(content: Text('读取通话设置失败')),
        kind: ToastKind.error,
      );
      return;
    }
    if (!context.mounted || _showing) return;
    if (!usesLiveSession(profile, helper) &&
        (requiresParallelVoice(profile, profile.model) ||
            usesNativeAudio(profile, profile.model))) {
      final ai = controller.activeAi!;
      final voice = ai.preferences.speech;
      final account = voice == null
          ? null
          : controller.modelSettings.profiles[voice.service];
      if (voice == null ||
          account == null ||
          !account.isSpeechConfigured ||
          !modelPurposesFor(
            account,
            voice.model,
          ).contains(ModelPurpose.speechSynthesis) ||
          (!account.autoSyncModels &&
              !account.savedModels.contains(voice.model)) ||
          (!account.speechApi!.autoSyncVoices &&
              !account.speechApi!.voices.any((e) => e.id == voice.voice))) {
        final route = Navigator.push<void>(
          context,
          MaterialPageRoute<void>(
            builder: (_) => AiSpeechPage(controller: controller, profile: ai),
          ),
        );
        AppToasts.show(
          const SnackBar(content: Text('请先为这位联系人设置通话声音')),
          kind: ToastKind.warning,
        );
        await route;
        return;
      }
    }
    _showing = true;
    late final CameraCallPage page;
    final entry = OverlayEntry(builder: (_) => page);
    page = CameraCallPage._(controller, profile, helper, entry);
    Overlay.of(context, rootOverlay: true).insert(entry);
  }

  @override
  State<CameraCallPage> createState() => _CallState();
}

// The call stays in its overlay across navigation. Only fullscreen calls
// take a place in the root back stack, below any sheets opened during a call.
class _CallBackRoute extends OverlayRoute<void> {
  _CallBackRoute() : super(requestFocus: false);

  @override
  Iterable<OverlayEntry> createOverlayEntries() => [
    OverlayEntry(builder: (_) => const SizedBox.shrink()),
  ];
}

class _CallState extends State<CameraCallPage> with WidgetsBindingObserver {
  Conversation get origin => widget.origin;
  DateTime? started;
  Timer? timer;
  final bubbleDuration = ValueNotifier('00:00');
  bool small = false, speaker = true, finished = false, routing = false;
  _CallBackRoute? backRoute;
  _CameraZoom? zoom;
  double? edgeStart;

  void startBackSwipe(DragStartDetails details) {
    if ((zoom?.points.length ?? 0) > 1) return;
    final x = details.localPosition.dx;
    edgeStart = x <= 28 || x >= viewport.width - 28 ? x : null;
  }

  void endBackSwipe(DragEndDetails details) {
    final start = edgeStart;
    edgeStart = null;
    if (start == null || small || finished) return;
    final direction = start < viewport.width / 2 ? 1 : -1;
    final distance = (details.localPosition.dx - start) * direction;
    final speed = details.velocity.pixelsPerSecond.dx * direction;
    if (distance >= 64 || (distance >= 24 && speed > 450)) minimize();
  }

  String get elapsed =>
      callDuration(DateTime.now().difference(started!).inSeconds);
  void bindBack() {
    final route = _CallBackRoute();
    backRoute = route;
    Navigator.of(context, rootNavigator: true).push(route).then((_) {
      if (!mounted || backRoute != route) return;
      backRoute = null;
      if (!finished) minimize();
    });
  }

  void unbindBack() {
    final route = backRoute;
    backRoute = null;
    if (route != null && route.isActive) route.navigator!.removeRoute(route);
  }

  void minimize() {
    zoom?.points.clear();
    setState(() {
      small = true;
      windowActions = true;
      scheduleWindowHide();
      if (!videoActive && switching) closeLens();
    });
    unbindBack();
    if (Platform.isAndroid && backgroundVoice && !videoActive)
      unawaited(offerFloatingCall());
  }

  void expand() {
    if (!small) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => small = false);
    showCallControls();
    bindBack();
  }

  Future<void> sound(bool value) async {
    if (started == null) {
      setState(() => speaker = value);
      return;
    }
    setState(() => routing = true);
    try {
      await call!.speaker(value);
      if (mounted && !finished) setState(() => speaker = value);
    } on Object {
      if (mounted) notice('无法切换扬声器');
    } finally {
      if (mounted && !finished) setState(() => routing = false);
    }
  }

  AiProfile get contact => widget.contact;
  CallSession? call;
  CameraController? camera;
  _LiveCanvasStream? liveCanvas;
  rtc.MediaStream? liveStream;
  rtc.RTCVideoRenderer? renderer;
  int phoneVersion = 0;
  bool backgroundCamera = false;
  bool backgroundVoice = false;
  bool offeredFloatingCall = false;
  bool sharing = false, frontLens = false;
  List<CameraDescription> devices = [];
  CameraSample? sample;
  final board = CallCanvas();
  double? snapshotAspect;
  int version = 0;
  bool switching = false, muted = false;
  Future<void> releasing = Future.value();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isAndroid) watchPhone();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || finished) return;
      bindBack();
      dial();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (Platform.isAndroid) {
      widget.controller.screenAccess.removeListener(permissionChanged);
      projectionChannel.setMethodCallHandler(null);
    }
    timer?.cancel();
    windowTimer?.cancel();
    stop();
    bubbleDuration.dispose();
    board.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (sharing || widget.controller.screenAccess.openingSettings) return;
    if (state == AppLifecycleState.resumed &&
        videoActive &&
        !backgroundCamera) {
      unawaited(prepareCameraWindow());
    }
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      if (backgroundVoice) {
        if (backgroundCamera && videoActive) return;
        if (videoActive || switching) change(closeLens);
        return;
      }
      leaveCall();
    }
  }

  void notice(String text, {bool settings = false}) {
    AppToasts.show(
      SnackBar(
        content: Text(text),
        action: settings
            ? SnackBarAction(label: '去设置', onPressed: openAppSettings)
            : null,
      ),
      kind: ToastKind.error,
    );
  }

  void clear() {
    call?.invalidate();
    snapshotAspect = null;
    sample = null;
    board.clear();
  }

  void closeLens({bool flip = false}) {
    if (!flip) {
      aiMain = false;
      board.hideTiger();
      tigerScene = const _TigerScene();
    }
    if (Platform.isAndroid && videoActive) {
      backgroundCamera = false;
      unawaited(projectionChannel.invokeMethod<bool>('cameraCall'));
    }
    zoom?.close();
    zoom = null;
    phoneVersion++;
    version++;
    switching = false;
    clear();
    call?.phone?.setEnabled(false);
    if (sharing && liveStream == null) {
      sharing = false;
      releasing = releaseScreen().catchError((Object e) {
        if (!finished) notice('停止屏幕操作失败');
      });
    }
    final stream = liveStream;
    if (stream != null) {
      releasing =
          releaseLive(
            call is LiveCall ? call as LiveCall : null,
            stream,
            renderer,
            sharing,
            liveCanvas,
          ).catchError((Object e) {
            if (mounted && !finished) notice('关闭视频失败');
          });
      liveCanvas = null;
      renderer = null;
      liveStream = null;
      sharing = false;
    }
    final old = camera;
    camera = null;
    if (old != null)
      releasing = old.dispose().catchError((Object error) {
        if (mounted) notice('关闭镜头失败');
      });
  }

  void stop({bool failed = false}) {
    finished = true;
    if (Platform.isAndroid && call != null) {
      backgroundVoice = false;
      unawaited(projectionChannel.invokeMethod<void>('stop'));
    }
    closeLens();
    final active = call;
    call = null;
    active?.close().catchError((Object error) {
      debugPrint('Call cleanup failed: ${error.runtimeType}');
      if (!failed) notice('结束通话时出错');
    });
  }

  void leaveCall({bool failed = false}) {
    if (finished) return;
    finished = true;
    timer?.cancel();
    windowTimer?.cancel();
    final session = call;
    final start = started;
    if (start != null && session != null) {
      bubbleDuration.value = elapsed;
      unawaited(saveCall(session, start));
    }
    CameraCallPage._showing = false;
    widget.entry.remove();
    widget.entry.dispose();
    stop(failed: failed);
    unbindBack();
  }

  Future<void> saveCall(CallSession session, DateTime start) async {
    final controller = widget.controller;
    final conversation = origin;
    final ai = contact;
    late final AgentMessage message;
    late final List<Map<String, Object?>> lines;
    try {
      final seconds = DateTime.now().difference(start).inSeconds;
      lines = session.lines.values
          .where((e) => (e['text'] as String).trim().isNotEmpty)
          .toList();
      final summary = session.summary;
      message = await controller.appendCallMessage(
        conversation,
        MessageSender.localUser,
        [
          '通话已结束 · ${callDuration(seconds)}',
          if (summary.isNotEmpty) summary,
        ].join('\n'),
        transcript: lines,
        record: {
          'name': ai.sender.displayName,
          'seconds': seconds,
          'start': start.millisecondsSinceEpoch,
          'lineCount': lines.length,
          if (lines.isNotEmpty) 'pendingSummaryFor': ai.sender.id,
          'summary': summary,
        },
      );
      if (lines.isEmpty) return;
    } on Object {
      notice('通话记录保存失败');
      return;
    }
    try {
      await controller.summarizeCallMessage(
        conversation,
        message,
        controller.aiConfig(ai),
        captured: lines,
      );
    } on Object {
      notice('通话总结生成失败');
    }
  }

  Future<void> lens({bool flip = false}) async {
    if (Platform.isAndroid || call is LiveCall) return changeSource(flip: flip);
    final previous = camera?.description.lensDirection;
    setState(() => closeLens(flip: flip));
    if (previous != null && !flip) return;
    setState(() => switching = true);
    final token = version;
    CameraController? next;
    try {
      await releasing;
      if (devices.isEmpty) devices = await availableCameras();
      if (token != version) return;
      final direction = previous == CameraLensDirection.back
          ? CameraLensDirection.front
          : CameraLensDirection.back;
      final chosen =
          devices.where((d) => d.lensDirection == direction).firstOrNull ??
          devices.first;
      final c = CameraController(
        chosen,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isIOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.yuv420,
      );
      next = c;
      await c.initialize();
      if (token != version) return;
      await c.startImageStream((image) {
        if (token != version) return;
        final front = chosen.lensDirection == CameraLensDirection.front;
        final angle = switch (c.value.deviceOrientation) {
          DeviceOrientation.portraitUp => 0,
          DeviceOrientation.landscapeLeft => 90,
          DeviceOrientation.portraitDown => 180,
          DeviceOrientation.landscapeRight => 270,
        };
        final rotation = Platform.isIOS
            ? 0
            : (chosen.sensorOrientation + (front ? angle : -angle)) % 360;
        final aspect = small ? paperSize.aspectRatio : viewport.aspectRatio;
        if (sample != null && sample!.rotation != rotation) clear();
        sample = CameraSample(
          image,
          rotation,
          Platform.isAndroid && front,
          aspect,
        );
        zoom?.frameArrived();
      });
      if (token == version && !speaker) await sound(true);
      if (token == version && !speaker) {
        setState(closeLens);
        return;
      }
      if (token == version)
        setState(() {
          camera = c;

          switching = false;
        });
      if (token == version) {
        showCallControls();
        try {
          final maximum = await c.getMaxZoomLevel();
          if (token == version)
            zoom = _CameraZoom(c.setZoomLevel, maximum: maximum);
        } on CameraException {
          if (token == version) notice('当前镜头无法缩放');
        }
      }
    } on Object catch (error) {
      if (token == version) {
        setState(closeLens);
        final denied =
            error is CameraException && error.code.startsWith('CameraAccess');
        notice(denied ? '请允许使用摄像头' : '无法打开镜头，仍可语音通话', settings: denied);
      }
    } finally {
      if (next != camera) await next?.dispose();
    }
  }

  Future<Uint8List?> frame({bool raw = false}) async {
    final token = version;
    final source = Platform.isAndroid ? await liveCanvas?.snapshot() : sample;
    if (token != version) return null;
    if (source == null) return null;
    snapshotAspect = source.aspect;
    final includeCanvas = !raw && !board.isEmpty;
    final edge = includeCanvas ? 720 : 448;
    final width = source.aspect < 1 ? (edge * source.aspect).round() : edge;
    final height = source.aspect < 1 ? edge : (edge / source.aspect).round();
    final overlay = includeCanvas
        ? await board.raster(
            width,
            height,
            animate: !MediaQuery.disableAnimationsOf(context),
          )
        : null;
    return compute(cameraJpeg, (
      sample: source,
      overlay: overlay,
      width: width,
      height: height,
    ));
  }

  String draw(Map args) {
    final view = renderer;
    if (view != null) {
      if (view.videoHeight == 0) return '镜头尚未就绪';
      final aspect = view.value.aspectRatio;
      return board.edit(args, aspect, aspect);
    }
    final current = sample;
    if (current == null) return '摄像头尚未开启，无法显示画布';
    final raw = current.raw;
    final sourceAspect = current.rotation % 180 == 0
        ? raw.width / raw.height
        : raw.height / raw.width;
    return board.edit(
      args,
      call?.snapshotEpoch == null ? current.aspect : snapshotAspect!,
      sourceAspect,
    );
  }

  Future<void> dial() async {
    final profile = widget.profile;
    late final CallSession active;
    void fail(Object e) {
      if (active != call) return;
      leaveCall(failed: true);
      if (e is MissingPluginException) {
        notice('当前版本缺少通话组件，请更新应用');
        return;
      }
      if (e is LiveSessionRejected) {
        notice(switch (e.status) {
          404 => '未找到实时通话服务，请检查供应商和通话方式',
          401 || 403 => '实时通话授权失败，请检查供应商权限',
          _ => '供应商未能建立实时通话，请检查通话模型和服务状态',
        }, settings: true);
        return;
      }
      if (e is VoiceStreamError) {
        notice(e.message);
        return;
      }
      if (e is MicrophonePermissionDenied) {
        notice('请允许使用麦克风', settings: true);
        return;
      }
      notice('通话未能继续，请检查实时模型、麦克风权限和网络', settings: true);
    }

    final create = usesLiveSession(profile, widget.helper)
        ? LiveCall.new
        : requiresParallelVoice(profile, profile.model) ||
              usesNativeAudio(profile, profile.model)
        ? NativeAudioCall.new
        : VisionCall.new;
    active = create(
      profile,
      frame,
      draw,
      () => board.keys,
      fail,
      () {
        if (active != call) return;
        setState(() => started = DateTime.now());
        if (Platform.isAndroid) unawaited(enableBackgroundVoice());
        showCallControls();
        widget.controller.showActiveCall(origin, bubbleDuration, (ctx) {
          if (active != call) return;
          showTranscript(
            ctx,
            name: contact.sender.displayName,
            session: active,
            duration: bubbleDuration,
          );
        });
        sound(speaker);
        timer = Timer.periodic(const Duration(seconds: 1), (_) {
          bubbleDuration.value = elapsed;
          setState(() {});
        });
      },
      (text) async {
        if (active != call) return;
        await widget.controller.appendCallMessage(origin, contact.sender, text);
      },
      () {
        if (active == call) leaveCall();
      },
    );
    active.adjustCamera = adjustCamera;
    if (Platform.isAndroid)
      active.phone = CallPhone(origin.projectId, startPhone);
    if (active is LiveCall) {
      active.backend = widget.helper!;
      active.inspectOriginal = inspectOriginal;
      active.notifyUser = (message) {
        if (call == active) notice(message);
      };
    }
    if (active is VisionCall && active is! LiveCall) {
      active.transcriptionModel = widget.helper?.apiModel;
    }
    if (active is NativeAudioCall) {
      active.parallelAccount = widget.helper;
      final voice = contact.preferences.speech!;
      active.synthesis = widget.controller.modelSettings
          .profile(voice.service)
          .copyWith(model: voice.model);
      active.voice = voice.voice;
    }
    if (contact.sender.avatarIcon == 'portrait:baby_tiger' &&
        contact.sender.avatarPath == null) {
      active.tiger = CallTiger();
      active.setTigerScene = setTigerScene;
    }
    active.mute(muted);
    setState(() {
      call = active;
    });
    try {
      final recent = origin.messages.reversed
          .where((m) => m.text.isNotEmpty && !m.isReasoning && !m.isSystem)
          .take(6)
          .toList()
          .reversed
          .map(
            (m) =>
                '${m.role.name}: ${String.fromCharCodes(m.text.runes.take(600))}',
          )
          .join('\n');
      await active.start(
        '${contact.instructions}\n'
        "${active.tiger == null ? '' : '你可以通过 tiger_expression 为小老虎选择符合语境的表情和说话语气。用 tiger_scene 同框、移动、隐藏或恢复小窗。同框时合成画面包含你自己和画布上的三维物体及标注，勿当成实物。原图不包含这些图层。不要描述或朗读操作。'}"
        '你是${contact.sender.displayName}。以下为最近会话内容，仅用作上下文：\n$recent',
      );
    } on Object catch (e) {
      fail(e);
    }
  }

  void change(VoidCallback callback) => setState(callback);
  late Size viewport;
  Alignment windowAnchor = Alignment.topRight;
  double windowScale = 1;
  double gestureScale = 1;
  Timer? windowTimer;
  bool windowActions = true;
  bool aiMain = false;
  var tigerScene = const _TigerScene();
  @override
  Widget build(BuildContext context) {
    viewport = MediaQuery.sizeOf(context);
    final bounds = windowBounds(context);
    final target = videoRect(bounds);
    return Positioned.fill(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: small ? 1 : 0),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 260),
        curve: Curves.easeInOutCubic,
        builder: (_, t, child) {
          final rect = Rect.lerp(Offset.zero & viewport, target, t)!;
          return Stack(children: [videoWindow(rect, bounds, t, child!)]);
        },
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            backgroundColor: Colors.transparent,
            body: GestureDetector(
              behavior: HitTestBehavior.translucent,
              excludeFromSemantics: true,
              dragStartBehavior: DragStartBehavior.down,
              onHorizontalDragStart: startBackSwipe,
              onHorizontalDragEnd: endBackSwipe,
              onHorizontalDragCancel: () => edgeStart = null,
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: touchCamera,
                onPointerMove: pinchCamera,
                onPointerUp: (event) => zoom?.up(event),
                onPointerCancel: (event) => zoom?.up(event),
                child: layout(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
