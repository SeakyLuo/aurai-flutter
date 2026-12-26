import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:record/record.dart';

class MicrophonePermissionDenied implements Exception {}

/// 16 kHz or 24 kHz, signed little-endian PCM, one channel. Keep 240 ms before onset.
class CallMicrophone {
  CallMicrophone(
    this.onStart,
    this.onSpeech,
    this.failure, {
    required this.sampleRate,
  });
  final int sampleRate;
  final void Function() onStart;
  final void Function(Uint8List) onSpeech;
  final void Function(Object) failure;
  void Function(Uint8List)? streamAudio;
  final _recorder = AudioRecorder();
  StreamSubscription<Uint8List>? _stream;
  final _lead = Queue<Uint8List>();
  final _speech = BytesBuilder(copy: false);
  late final int _size = sampleRate ~/ 50 * 2;
  late final _block = Uint8List(_size);
  int _used = 0, _hot = 0, _quiet = 0;
  double _floor = 90;
  bool _muted = false, _closed = false, playing = false;
  bool get talking => _speech.isNotEmpty;

  Future<void> open() async {
    if (!await _recorder.hasPermission()) throw MicrophonePermissionDenied();
    if (_closed) return;
    final stream = await _recorder.startStream(
      RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: sampleRate,
        numChannels: 1,
        noiseSuppress: true,
        echoCancel: true,
        streamBufferSize: _size * 2,
        audioRouteChange: AudioRouteChangeMode.follow,
        audioInterruption: AudioInterruptionMode.pauseResume,
        androidConfig: const AndroidRecordConfig(
          audioSource: AndroidAudioSource.voiceCommunication,
          audioManagerMode: AudioManagerMode.modeInCommunication,
        ),
      ),
    );
    if (_closed) return;
    _stream = stream.listen(
      _receive,
      onError: failure,
      onDone: () {
        if (!_closed) failure(StateError('麦克风已断开'));
      },
    );
  }

  void _receive(Uint8List chunk) {
    if (_muted || _closed) return;
    streamAudio?.call(chunk);
    if (streamAudio != null && !playing) return;
    int i = 0;
    while (i < chunk.length) {
      final n = math.min(chunk.length - i, _size - _used);
      _block.setRange(_used, _used + n, chunk, i);
      i += n;
      _used += n;
      if (_used == _size) {
        _used = 0;
        _process(Uint8List.fromList(_block));
      }
    }
  }

  void _process(Uint8List block) {
    final samples = ByteData.sublistView(block);
    var power = 0;
    for (int i = 0; i < _size; i += 2) {
      final v = samples.getInt16(i, Endian.little);
      power += v * v;
    }
    final rms = math.sqrt(power / (_size ~/ 2));
    final voiced = rms > math.max(playing ? 850 : 330, _floor * 3);
    if (streamAudio != null) {
      _hot = voiced ? _hot + 1 : 0;
      if (_hot >= 4) {
        _hot = 0;
        onStart();
      }
      return;
    }
    if (!talking) {
      _lead.add(block);
      if (_lead.length > 12) _lead.removeFirst();
      if (!voiced) {
        _floor = .96 * _floor + .04 * rms;
        _hot = 0;
        return;
      }
      if (++_hot < (playing ? 7 : 4)) return;
      onStart();
      for (final data in _lead) {
        _speech.add(data);
      }
      _lead.clear();
      _hot = 0;
      return;
    }
    _speech.add(block);
    _quiet = voiced ? 0 : _quiet + 1;
    // Each block is 20 ms. A short gap submits audio; the model decides whether to speak.
    if (_quiet >= 12 || _speech.length >= 32000 * 30) {
      onSpeech(takeSpeech());
    }
  }

  Uint8List takeSpeech() {
    final pcm = _speech.takeBytes();
    // Keep 120 ms of trailing audio so quiet final syllables survive.
    final trim = math.max(0, _quiet - 6) * _size;
    _quiet = 0;
    return Uint8List.sublistView(pcm, 0, pcm.length - trim);
  }

  void mute(bool value) {
    _muted = value;
    _lead.clear();
    _speech.clear();
    _hot = _quiet = _used = 0;
  }

  Future<void> close() async {
    _closed = true;
    mute(true);
    await _stream?.cancel();
    await _recorder.dispose();
  }
}
