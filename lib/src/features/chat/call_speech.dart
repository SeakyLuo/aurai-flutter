import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../../domain/model_provider.dart';
import '../../providers/speech_synthesis_client.dart';
import 'speech_audio_playback.dart';

abstract interface class VoiceOutput {
  void update(String text, {bool done = false});
  Future<void> get drained;
  Future<void> close();
}

class CallSpeech implements VoiceOutput {
  CallSpeech(
    this._client,
    this.trace,
    this.account,
    this.voice,
    this.caption,
    this.started,
    this.ended,
    this.failure,
  );
  final ModelConfig account;
  final String voice;
  final void Function(String) caption;
  String _spoken = '';
  final void Function() started, ended;
  final void Function(Object) failure;
  final SpeechSynthesisClient _client;
  final void Function(String) trace;
  bool _released = false;

  // Only a drained turn may return its connection to the current call.
  SpeechSynthesisClient? releaseClient() {
    if (_audio.stopped) return null;
    _released = true;
    return _client;
  }

  void _cancelSynthesis() {
    if (!_released) _client.close();
  }

  late final _audio = SpeechAudioPlayback(
    onStop: _cancelSynthesis,
    forCall: true,
  );
  bool _stopped = false;
  int _offset = 0;
  Future<void> _playing = Future.value();
  Future<void> _tail = Future.value();

  void update(String text, {bool done = false}) {
    if (_stopped || text.length <= _offset) return;
    final rest = text.substring(_offset);
    final first = _offset == 0
        ? RegExp(r'[。！？!?\n]|\.(?=\s)|(?<=.{5})[，,；;]').firstMatch(rest)
        : null;
    final boundary =
        first?.end ??
        (done
            ? rest.length
            : RegExp(r'[。！？!?\n]|\.(?=\s)').allMatches(rest).lastOrNull?.end);
    if (boundary == null) return;
    final sentence = rest.substring(0, boundary).trim();
    _offset += boundary;
    if (sentence.isNotEmpty) {
      _tail = _tail.then((_) => _say(sentence)).catchError((Object e) {
        if (!_stopped) failure(e);
      });
    }
    if (first != null && boundary < rest.length) update(text, done: done);
  }

  Future<void> _say(String text) async {
    if (_stopped) return;
    final api = account.speechApi!;
    for (final part in speechSegments(text, api.maxCharacters)) {
      if (_stopped) return;
      trace('synthesis requested');
      final bytes = await _client
          .synthesize(account, voice, part)
          .timeout(const Duration(seconds: 45));
      if (_stopped) return;
      trace('audio received');
      await _playing;
      if (_stopped) return;
      _playing = _play(bytes, api.fileExtension, part).catchError((Object e) {
        if (!_stopped) failure(e);
      });
    }
  }

  Future<void> _play(List<int> bytes, String extension, String part) async {
    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}/call-${identityHashCode(this)}.$extension',
    );
    try {
      await file.writeAsBytes(bytes);
      if (_stopped) return;
      await _audio.acquire();
      if (!_stopped)
        await _audio.playFiles(
          [file.path],
          onStarted: () {
            started();
            _spoken += part;
            caption(_spoken);
          },
        );
    } finally {
      ended();
      if (await file.exists()) await file.delete();
    }
  }

  Future<void> get drained async {
    await _tail;
    await _playing;
  }

  Future<void> close() async {
    _stopped = true;
    await _audio.stop();
    await drained;
    await _audio.dispose();
  }
}
