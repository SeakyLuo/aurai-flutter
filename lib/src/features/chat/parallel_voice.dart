import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:flutter/services.dart';
import '../../domain/model_provider.dart';
import 'call_speech.dart';

class VoiceStreamError implements Exception {
  const VoiceStreamError(this.message);
  final String message;
}

bool usesTranscriptionSession(String model) => model == 'gpt-transcribe';

class _Session {
  _Session(this.account, this.model, this.options, this.event, this.failure);
  final ModelConfig account;
  final String model;
  final Map<String, Object?> options;
  final void Function(Map) event;
  final void Function(Object) failure;
  final _ready = Completer<void>();
  WebSocket? _socket;
  bool closed = false;
  int _sequence = 0;

  Future<void> open() async {
    final base = Uri.parse(account.baseUrl);
    final uri = usesTranscriptionSession(model)
        ? base.replace(
            scheme: 'wss',
            path: '${base.path.replaceFirst(RegExp(r'/$'), '')}/realtime',
            queryParameters: {'intent': 'transcription'},
          )
        : Uri(
            scheme: 'wss',
            host: base.host,
            path: '/api-ws/v1/realtime',
            queryParameters: {'model': model},
          );
    final WebSocket socket;
    try {
      socket = await WebSocket.connect(
        uri.toString(),
        headers: {'Authorization': 'Bearer ${account.apiKey}'},
      );
    } on IOException {
      if (closed) return;
      throw _connectionError;
    }
    if (closed) {
      await socket.close();
      return;
    }
    _socket = socket;
    socket.pingInterval = const Duration(seconds: 15);
    socket.listen(
      (raw) {
        if (closed) return;
        try {
          final data = jsonDecode(raw as String) as Map;
          switch (data['type']) {
            case 'session.created':
              send('session.update', {'session': options});
            case 'session.updated':
              if (!_ready.isCompleted) _ready.complete();
            case 'error':
            case 'conversation.item.input_audio_transcription.failed':
              _fail();
            default:
              event(data);
          }
        } on Object {
          _fail();
        }
      },
      onError: (Object e) => _fail(),
      onDone: _fail,
    );
    await _ready.future;
  }

  VoiceStreamError get _connectionError => VoiceStreamError(
    '${account.displayName}实时${options.containsKey('voice') ? '合成' : '识别'}连接失败，请检查服务权限和网络',
  );
  void _fail() {
    if (closed) return;
    final error = _connectionError;
    if (!_ready.isCompleted) {
      _ready.completeError(error);
    } else {
      failure(error);
    }
    close();
  }

  void send(String type, [Map<String, Object?> data = const {}]) {
    if (!closed)
      _socket!.add(
        jsonEncode({'event_id': 'event_${++_sequence}', 'type': type, ...data}),
      );
  }

  void close() {
    if (closed) return;
    closed = true;
    if (!_ready.isCompleted) _ready.complete();
    unawaited(_socket?.close());
  }
}

class VoiceListener {
  VoiceListener(this.account, this.onStart, this.onText, this.failure);
  final ModelConfig account;
  final void Function() onStart;
  final void Function(String, bool) onText;
  final void Function(Object) failure;
  String? _item;
  final _partial = StringBuffer();

  late final _session = _Session(
    account,
    account.apiModel,
    usesTranscriptionSession(account.apiModel)
        ? {
            'type': 'transcription',
            'audio': {
              'input': {
                'format': {'type': 'audio/pcm', 'rate': 24000},
                'transcription': {'model': account.apiModel},
                'turn_detection': {
                  'type': 'server_vad',
                  'silence_duration_ms': 300,
                },
              },
            },
          }
        : {
            'input_audio_format': 'pcm',
            'sample_rate': 16000,
            'turn_detection': {
              'type': 'server_vad',
              'threshold': 0.0,
              'silence_duration_ms': 300,
            },
          },
    _event,
    failure,
  );

  Future<void> open() => _session.open().timeout(const Duration(seconds: 12));

  void _event(Map e) {
    final item = e['item_id'];
    switch (e['type']) {
      case 'input_audio_buffer.speech_started':
        _partial.clear();
        _item = item as String;
        onStart();
      case 'conversation.item.input_audio_transcription.delta':
        if (item != _item) return;
        _partial.write(e['delta'] as String);
        onText(_partial.toString(), false);
      case 'conversation.item.input_audio_transcription.text':
        if (item == _item) onText('${e["text"]}${e["stash"]}', false);
      case 'conversation.item.input_audio_transcription.completed':
        if (item != _item) return;
        _item = null;
        onText(e['transcript'] as String, true);
    }
  }

  void append(Uint8List data) {
    _session.send('input_audio_buffer.append', {'audio': base64Encode(data)});
  }

  void reset() {
    _item = null;
  }

  void close() {
    if (!usesTranscriptionSession(account.apiModel) &&
        _session._ready.isCompleted)
      _session.send('session.finish');
    _session.close();
  }
}

class PcmSpeech implements VoiceOutput {
  PcmSpeech(
    ModelConfig account,
    String voice,
    this.caption,
    this.started,
    this.ended,
    this.failure,
    this.trace,
  ) {
    _session = _Session(
      account,
      account.apiModel,
      {
        'mode': 'server_commit',
        'voice': voice,
        'response_format': 'pcm',
        'sample_rate': 24000,
      },
      _event,
      _fail,
    );
    _open();
  }
  static const _channel = MethodChannel('aurai/call_pcm');
  static int _next = 0;
  final String _id = 'pcm_${++_next}';
  final void Function() started, ended;
  final void Function(String) caption;
  String _text = '';
  final void Function(Object) failure;
  final void Function(String) trace;
  late final _Session _session;
  final _done = Completer<void>();
  final _pending = StringBuffer();
  bool _ready = false, _finishing = false, _playing = false, _closed = false;
  int _offset = 0;
  Future<void> _writes = Future.value();

  Future<void> _open() async {
    try {
      await _session.open().timeout(const Duration(seconds: 12));
      if (_closed) return;
      _ready = true;
      _flush();
    } on Object catch (e) {
      _fail(e);
    }
  }

  void _fail(Object e) {
    if (_closed) return;
    unawaited(close());
    failure(e);
  }

  void _event(Map e) {
    switch (e['type']) {
      case 'response.audio.delta':
        final data = base64Decode(e['delta'] as String);
        if (data.isEmpty) return;
        _writes = _writes
            .then((_) async {
              if (_closed) return;
              if (!_playing) {
                trace('audio received');
                await _channel.invokeMethod<void>('start', {'id': _id});
                if (_closed) return;
                _playing = true;
                started();
              }
              final frames = await _channel.invokeMethod<int>('write', {
                'id': _id,
                'data': data,
              });
              // PCM has no word timestamps. Pace captions from the playback
              // head (24 kHz), then publish the exact text when drained.
              if (!_closed) {
                caption(_text.characters.take(1 + frames! ~/ 4800).toString());
              }
            })
            .catchError(_fail);
      case 'session.finished':
        _session.close();
        _writes = _writes
            .then((_) async {
              if (_closed) return;
              if (!_playing) throw const VoiceStreamError('语音合成服务没有返回音频');
              await _channel.invokeMethod<void>('drain', {'id': _id});
              if (!_closed) {
                ended();
                _done.complete();
              }
            })
            .catchError(_fail);
    }
  }

  @override
  void update(String text, {bool done = false}) {
    if (_closed || text.length <= _offset) return;
    _text = text;
    _pending.write(text.substring(_offset));
    _offset = text.length;
    _flush();
  }

  void _flush() {
    if (!_ready || _closed) return;
    if (_pending.isNotEmpty) {
      _session.send('input_text_buffer.append', {'text': _pending.toString()});
      _pending.clear();
    }
    if (_finishing) _session.send('session.finish');
  }

  @override
  Future<void> get drained {
    _finishing = true;
    _flush();
    return _done.future.timeout(const Duration(minutes: 3));
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _session.close();
    if (!_done.isCompleted) _done.complete();
    await _channel.invokeMethod<void>('stop', {'id': _id});
  }
}
