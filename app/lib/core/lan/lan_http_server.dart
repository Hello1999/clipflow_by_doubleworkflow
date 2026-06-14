import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'lan_peer.dart';
import '../file/file_transfer_service.dart';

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
  final void Function(FileTransferRequest, String fromIp)? onFileRequest;
  final void Function(String transferId)? onFileAccept;
  final void Function(String transferId)? onFileReject;
  final void Function(String transferId, Uint8List bytes)? onFileData;

  HttpServer? _server;

  LanHttpServer({
    required this.onClipReceived,
    this.onFileRequest,
    this.onFileAccept,
    this.onFileReject,
    this.onFileData,
  });

  Future<void> start() async {
    final router = Router()
      ..get('/ping', (_) => Response.ok('pong'))
      ..post('/clip', _handleClip)
      ..post('/file-request', _handleFileRequest)
      ..post('/file-accept', _handleFileAccept)
      ..post('/file-reject', _handleFileReject)
      ..post('/file/<id>', _handleFileData);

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

  Future<Response> _handleFileRequest(Request req) async {
    try {
      final connInfo = req.context['shelf.io.connection_info'] as HttpConnectionInfo?;
      final fromIp = connInfo?.remoteAddress.address ?? '';
      final body = await req.readAsString();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final fileReq = FileTransferRequest.fromJson(json);
      onFileRequest?.call(fileReq, fromIp);
      return Response.ok('ok');
    } catch (_) {
      return Response(400, body: 'bad request');
    }
  }

  Future<Response> _handleFileAccept(Request req) async {
    try {
      final body = await req.readAsString();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final transferId = json['transferId'] as String;
      onFileAccept?.call(transferId);
      return Response.ok('ok');
    } catch (_) {
      return Response(400, body: 'bad request');
    }
  }

  Future<Response> _handleFileReject(Request req) async {
    try {
      final body = await req.readAsString();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final transferId = json['transferId'] as String;
      onFileReject?.call(transferId);
      return Response.ok('ok');
    } catch (_) {
      return Response(400, body: 'bad request');
    }
  }

  Future<Response> _handleFileData(Request req, String id) async {
    try {
      final bodyList = await req.read().toList();
      final bytes = Uint8List.fromList(bodyList.expand((b) => b).toList());
      onFileData?.call(id, bytes);
      return Response.ok('ok');
    } catch (_) {
      return Response(400, body: 'bad request');
    }
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}
