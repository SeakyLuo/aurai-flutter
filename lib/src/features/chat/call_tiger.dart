import 'dart:async';

import 'package:flutter/widgets.dart';

import 'avatar_background.dart';

enum TigerClip {
  idle(120),
  listen(94),
  think(98),
  nod(48),
  smile(66),
  laugh(64),
  shy(75),
  surprise(54),
  talk(92),
  cheer(84),
  gentle(90);

  const TigerClip(this.frames);
  final int frames;
  Duration get duration => Duration(milliseconds: (frames * 1000 / 30).round());
}

class CallTiger extends ValueNotifier<TigerClip> {
  CallTiger() : super(TigerClip.idle);

  static const gestures = [
    'nod',
    'smile',
    'laugh',
    'shy',
    'surprise',
    'listen',
    'think',
  ];
  static const tool = {
    'type': 'function',
    'name': 'tiger_expression',
    'description': '根据对话自然选择一次本人的小老虎表情或说话语气。不要朗读操作，不必每轮调用。',
    'parameters': {
      'type': 'object',
      'properties': {
        'gesture': {'type': 'string', 'enum': gestures},
        'tone': {
          'type': 'string',
          'enum': ['talk', 'cheer', 'gentle'],
        },
      },
      'additionalProperties': false,
    },
  };
  Timer? _gestureEnd, _speechEnd;
  TigerClip _rest = TigerClip.idle, _tone = TigerClip.talk;
  bool _talking = false;

  String choose(Map args) {
    final gesture = args['gesture'], tone = args['tone'];
    if ((gesture == null && tone == null) ||
        (gesture != null && !gestures.contains(gesture)) ||
        (tone != null && !const ['talk', 'cheer', 'gentle'].contains(tone))) {
      return '请选择已有的动作或语气';
    }
    if (tone != null) _tone = TigerClip.values.byName(tone as String);
    if (gesture != null) {
      final clip = TigerClip.values.byName(gesture as String);
      _gestureEnd?.cancel();
      value = clip;
      _gestureEnd = Timer(clip.duration, () {
        _gestureEnd = null;
        value = _talking ? _tone : _rest;
      });
    } else if (_talking && _gestureEnd == null) {
      value = _tone;
    }
    return 'ok';
  }

  void listen() {
    _gestureEnd?.cancel();
    _gestureEnd = null;
    _tone = TigerClip.talk;
    _rest = TigerClip.listen;
    stopSpeaking();
  }

  void think() {
    _rest = TigerClip.think;
    if (!_talking && _gestureEnd == null) value = _rest;
  }

  void speak() {
    _talking = true;
    _rest = TigerClip.idle;
    if (_gestureEnd == null) value = _tone;
  }

  // Live provides timestamped transcript deltas instead of playout events.
  void liveSpeech(int milliseconds) {
    speak();
    _speechEnd?.cancel();
    _speechEnd = Timer(
      Duration(milliseconds: milliseconds + 450),
      stopSpeaking,
    );
  }

  void stopSpeaking() {
    _speechEnd?.cancel();
    _talking = false;
    if (_gestureEnd == null) value = _rest;
  }

  @override
  void dispose() {
    _gestureEnd?.cancel();
    _speechEnd?.cancel();
    super.dispose();
  }
}

class TigerPortrait extends StatelessWidget {
  const TigerPortrait({
    super.key,
    required this.tiger,
    required this.color,
    required this.size,
    this.window = false,
  });
  final CallTiger tiger;
  final String color;
  final double size;
  final bool window;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(window ? size * .18 : size / 2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AvatarBackground.decode(color).gradient,
        ),
        child: SizedBox.square(
          dimension: size,
          child: ValueListenableBuilder(
            valueListenable: tiger,
            builder: (_, clip, _) => Image.asset(
              MediaQuery.disableAnimationsOf(context)
                  ? 'assets/avatars/baby_tiger.webp'
                  : 'assets/call_tiger/${clip.name}.webp',
              gaplessPlayback: true,
              fit: BoxFit.cover,
              semanticLabel: '小老虎',
            ),
          ),
        ),
      ),
    ),
  );
}
