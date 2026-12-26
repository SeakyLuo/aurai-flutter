import 'dart:async';
import 'dart:convert';
import 'call_session.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:http/http.dart' as http;

class VisionCall extends CallSession {
  VisionCall(
    super.config,
    super.frame,
    super.draw,
    super.canvasKeys,
    super.failure,
    super.connected,
    super.post,
    super.hangUp,
  );
  late final String _persona;
  String? transcriptionModel;
  int otherRounds = 0;

  bool responding = false, speaking = false, pendingText = false;
  Future<void> type(String text) async {
    phone?.newSpeech();
    phone?.listen(text);
    await send({
      'type': 'conversation.item.create',
      'item': {
        'type': 'message',
        'role': 'user',
        'content': [
          {'type': 'input_text', 'text': text},
        ],
      },
    });
    line('typed-${lines.length}', true, text);
    if (responding || speaking) {
      pendingText = true;
      return;
    }
    await answer();
  }

  Future<void> answer() async {
    tiger?.think();
    pendingText = false;
    responding = true;
    responsePhoneTicket = phone?.generation;
    responseCameraEpoch = epoch;
    frameBudget = 6;
    otherRounds = 0;
    await send({'type': 'response.create'});
  }

  void mute(bool value) {
    muted = value;
    for (final t in mic?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = !muted;
    }
  }

  final client = http.Client();
  RTCPeerConnection? peer;
  RTCDataChannel? channel;
  MediaStream? mic;
  int responseTurn = 0;
  int? responsePhoneTicket;
  int? responseCameraEpoch;
  Timer? timeout;
  Future<void> start(String persona) async {
    _persona = persona;
    timeout = Timer(
      const Duration(seconds: 30),
      () => failure(TimeoutException('连接超时')),
    );
    final pc = await createPeerConnection({
      'iceServers': <Map<String, String>>[],
    });
    if (closed) return pc.dispose();
    peer = pc;
    pc.onConnectionState = (s) {
      if (closed) return;
      if ([
        RTCPeerConnectionState.RTCPeerConnectionStateFailed,
        RTCPeerConnectionState.RTCPeerConnectionStateDisconnected,
        RTCPeerConnectionState.RTCPeerConnectionStateClosed,
      ].contains(s)) {
        failure(StateError('通话中断'));
      }
    };
    final stream = await navigator.mediaDevices.getUserMedia({
      'audio': {'echoCancellation': true, 'noiseSuppression': true},
      'video': false,
    });
    if (closed) return stream.dispose();
    mic = stream;
    mute(muted);
    await pc.addTrack(stream.getAudioTracks().single, stream);
    if (closed) return;
    final dc = await pc.createDataChannel('oai-events', RTCDataChannelInit());
    if (closed) return dc.close();
    channel = dc;
    dc.onMessage = (message) {
      if (!closed)
        handleEvent(message.text).catchError((Object e) {
          if (!closed) failure(e);
        });
    };
    await prepareVideo(pc);
    if (closed) return;
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    if (closed) return;
    final answer = await negotiate(
      Uri.parse(config.baseUrl),
      offer.sdp!,
      persona,
    );
    if (!closed)
      await pc.setRemoteDescription(RTCSessionDescription(answer, 'answer'));
  }

  Future<void> prepareVideo(RTCPeerConnection pc) async {}

  Future<String> negotiate(Uri base, String sdp, String persona) async {
    final req =
        http.MultipartRequest(
            'POST',
            base.replace(
              path:
                  '${base.path.replaceFirst(RegExp(r'/$'), '')}/realtime/calls',
            ),
          )
          ..followRedirects = false
          ..headers['Authorization'] = 'Bearer ${config.apiKey}'
          ..fields['sdp'] = sdp
          ..fields['session'] = jsonEncode({
            'type': 'realtime',
            'model': config.apiModel,
            'tools': availableTools,
            'instructions': instructions(persona),
            'audio': {
              'input': {
                if (transcriptionModel != null)
                  'transcription': {'model': transcriptionModel},
                'turn_detection': {
                  'type': 'server_vad',
                  'create_response': false,
                  'interrupt_response': true,
                },
              },
            },
          });
    final response = await http.Response.fromStream(await client.send(req));
    if (response.statusCode != 201 && response.statusCode != 200)
      throw http.ClientException(response.body);
    return response.body;
  }

  String transcript = '';
  Future<void> handleEvent(String raw) async {
    final event = jsonDecode(raw) as Map;
    switch (event['type']) {
      case 'session.created':
        timeout?.cancel();
        connected();
        if (closed || speaking || turn != 0 || responding) return;
        responding = true;
        await send({
          'type': 'response.create',
          'response': {
            'instructions': '$_persona\n${CallSession.openingChoice}',
            'tools': [CallSession.listenTool],
          },
        });
      case 'conversation.item.input_audio_transcription.delta':
        final id = event['item_id'] as String;
        final prior = lines[id]?['text'] as String? ?? '';
        line(id, true, prior + (event['delta'] as String));
      case 'conversation.item.input_audio_transcription.completed':
        phone?.listen(event['transcript'] as String);
        line(event['item_id'] as String, true, event['transcript'] as String);
      case 'response.output_audio_transcript.done':
        if (responseTurn == turn)
          line(
            event['item_id'] as String,
            false,
            event['transcript'] as String,
          );
      case 'input_audio_buffer.speech_started':
        phone?.newSpeech();
        tiger?.listen();
        speaking = true;
        turn++;
        snapshotEpoch = null;
      case 'input_audio_buffer.committed':
        speaking = false;
        lines.putIfAbsent(
          event['item_id'] as String,
          () => {'mine': true, 'text': ''},
        );
        await answer();
      case 'response.created':
        responseTurn = turn;
        transcript = '';
      case 'response.output_audio_transcript.delta':
        if (responseTurn != turn) return;
        transcript += event['delta'] as String;
        line(event['item_id'] as String, false, transcript);
      case 'output_audio_buffer.started':
        tiger?.speak();
      case 'output_audio_buffer.cleared':
      case 'output_audio_buffer.stopped':
        tiger?.stopSpeaking();
      case 'response.done':
        if (responseTurn != turn) return;
        final response = event['response'] as Map;
        if (response['status'] == 'failed') throw StateError(raw);
        responding = false;
        if (response['status'] == 'completed') {
          final actions = (response['output'] as List).where(
            (i) => i['type'] == 'function_call',
          );
          if (actions.any((item) => item['name'] == 'keep_listening')) {
            await send({
              'type': 'conversation.item.create',
              'item': {
                'type': 'function_call_output',
                'call_id': actions.first['call_id'],
                'output': 'ok',
              },
            });
            if (pendingText && !speaking && !closed) await answer();
            return;
          }
          final id = turn;
          responding = actions.isNotEmpty;
          for (final action in actions) {
            if (closed || turn != id) return;
            await tool(action as Map, id);
          }
          if (closed || turn != id) return;
          if (actions.isNotEmpty) {
            final phoneOnly = actions.every(
              (action) => action['name'] == 'phone',
            );
            final stopped =
                phoneOnly && phone?.canContinue(responsePhoneTicket) != true;
            if (!phoneOnly) otherRounds++;
            await send({
              'type': 'response.create',
              if (stopped || (!phoneOnly && otherRounds >= 10))
                'response': {'tool_choice': 'none'},
            });
            return;
          }
          responding = false;
        }
        if (pendingText && !speaking && !closed) await answer();
      case 'error':
        throw StateError(raw);
    }
  }

  Future<void> send(Map<String, Object?> data) =>
      channel!.send(RTCDataChannelMessage(jsonEncode(data)));
  Future<void> tool(Map action, int id) async {
    final outcome = await execute(
      action,
      id,
      phoneTicket: responsePhoneTicket,
      cameraEpoch: responseCameraEpoch,
    );
    if (outcome == null) return;
    final (result: result, picture: picture, epoch: key) = outcome;
    if (closed || id != turn) return;
    await send({
      'type': 'conversation.item.create',
      'item': {
        'type': 'function_call_output',
        'call_id': action['call_id'],
        'output': result,
      },
    });
    if (picture != null && !closed && id == turn && epoch == key) {
      await send({
        'type': 'conversation.item.create',
        'item': {
          'type': 'message',
          'role': 'user',
          'content': [
            {
              'type': 'input_image',
              'image_url': 'data:image/jpeg;base64,${base64Encode(picture)}',
            },
          ],
        },
      });
    }
  }

  Future<void> close() async {
    closed = true;
    tiger?.dispose();
    tiger = null;
    unawaited(transcriptChanges.close());
    timeout?.cancel();
    client.close();
    await Future.wait([
      if (mic != null) mic!.dispose(),
      if (channel != null) channel!.close(),
      if (peer != null) peer!.close(),
    ]);
    await peer?.dispose();
  }
}
