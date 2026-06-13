import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'lan_peer.dart';

class ClipPayload {
  final String clipId;
  final String type;
  final String content;

  ClipPayload({required this.clipId, required this.type, required this.content});

  factory ClipPayload.fromJson(Map<String, dynamic> j) {
    final clipId = j['clipId'];
    final type = j['type'];
    final content = j['content'];
    if (clipId is! String || type is! String || content is! String) {
      throw const FormatException('missing required fields');
    }
    return ClipPayload(clipId: clipId, type: type, content: content);
  }

  Map<String, dynamic> toJson() => {
    'clipId': clipId,
    'type': type,
    'content': content,
  };
}

class LanHttpServer {
  final void Function(ClipPayload) onClipReceived;

  HttpServer? _server;

  LanHttpServer({required this.onClipReceived});

  Future<void> start() async {
    final router = Router()
      ..get('/ping', (_) => Response.ok('pong'))
      ..post('/clip', _handleClip);

    final handler = const Pipeline()
        .addMiddleware(createMiddleware(
          errorHandler: (err, st) => Response.internalServerError(),
        ))
        .addHandler(router.call);

    _server = await shelf_io.serve(handler, InternetAddress.anyIPv4, kLanHttpPort);
  }

  Future<Response> _handleClip(Request req) async {
    try {
      final body = await req.readAsString();
      final json = jsonDecode(body) as Map<String, dynamic>;
      onClipReceived(ClipPayload.fromJson(json));
      return Response.ok('ok');
    } on FormatException {
      return Response(400, body: 'bad request');
    } catch (_) {
      return Response(400, body: 'bad request');
    }
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}
