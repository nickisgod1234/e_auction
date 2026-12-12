import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_error.dart';
import 'app_log.dart';
import 'legacy_guard.dart';
import 'server_clock.dart';

/// ตัวเชื่อมต่อเซิร์ฟเวอร์ตัวเดียวของทั้งแอป (ข้อ F3, S1, F2)
///
/// - ใช้ `http.Client` ตัวเดียวซ้ำ ไม่สร้างใหม่ทุกคำขอ
/// - ตรวจใบรับรอง https ตามปกติ (ห้ามใส่ badCertificateCallback)
/// - ทุกคำขอมีเวลารอ ([timeout]) ไม่ค้างไม่รู้จบ
/// - แปลง JSON ให้ และโยน [AppError] เมื่อมีปัญหา หน้าจอจึงแสดงข้อความได้ทันที
/// - ทาง cm-api ห้ามเรียก ERP / HR-API เดิม ([LegacyGuard])
/// - log ผ่าน [AppLog] (ปิดใน release และปิดบังเบอร์โทร) ไม่พิมพ์ body ทั้งก้อน
///
/// service เรียกผ่าน [ApiClient.instance] ส่วน test สร้างตัวใหม่ด้วย `MockClient`
class ApiClient {
  ApiClient({http.Client? client, this.timeout = const Duration(seconds: 20)})
      : _client = LegacyGuardClient(client ?? http.Client());

  /// ตัวที่ทั้งแอปใช้ test เปลี่ยนเป็นตัวปลอมได้
  static ApiClient instance = ApiClient();

  /// header ที่แนบไปทุกคำขอ เตรียมไว้แนบ token เมื่อ backend รองรับ (ข้อ B1)
  static Map<String, String> Function()? extraHeaders;

  final http.Client _client;
  final Duration timeout;

  /// ตัวเชื่อมต่อแบบคืน `http.Response` ให้ service เดิมที่ยังอ่าน status/body เอง
  /// ใช้ตัวเชื่อมต่อตัวเดียวกับ [ApiClient] (ตรวจใบรับรองตามปกติ) มีเวลารอ และตั้ง [ServerClock] ให้
  /// เป็นทางผ่านระหว่างย้าย service ไปใช้ [getJson]/[postJson] ทีละตัว ห้ามเรียก `close()`
  late final http.Client raw = _RawClient(_client, timeout);

  /// เหมือน [raw] แต่รอนานกว่า สำหรับส่งรูปหรือไฟล์ (มือถือเน็ตช้าอัปโหลดหลายรูปเกิน 20 วิได้)
  late final http.Client rawUpload = _RawClient(_client, const Duration(seconds: 90));

  /// GET แล้วแปลง JSON (ได้ Map หรือ List ตามที่เซิร์ฟเวอร์ส่งมา)
  Future<dynamic> getJson(String url, {Map<String, String>? query}) {
    final uri = _uri(url, query);
    return _send('GET', uri, () => _client.get(uri, headers: _headers()));
  }

  /// POST แบบฟอร์ม (application/x-www-form-urlencoded) ซึ่ง PHP ฝั่งเราใช้เป็นส่วนใหญ่
  Future<dynamic> postForm(String url, Map<String, String> fields,
      {Map<String, String>? query}) {
    final uri = _uri(url, query);
    return _send('POST', uri,
        () => _client.post(uri, headers: _headers(), body: fields));
  }

  /// POST แบบ JSON
  Future<dynamic> postJson(String url, Object body,
      {Map<String, String>? query}) {
    final uri = _uri(url, query);
    return _send(
        'POST',
        uri,
        () => _client.post(uri,
            headers: {..._headers(), 'Content-Type': 'application/json'},
            body: jsonEncode(body)));
  }

  /// POST แบบ multipart สำหรับส่งไฟล์ [files] คือ ชื่อช่อง → path ของไฟล์ในเครื่อง
  Future<dynamic> multipart(String url,
      {Map<String, String> fields = const {},
      Map<String, String> files = const {}}) {
    final uri = _uri(url, null);
    return _send('POST', uri, () async {
      final request = http.MultipartRequest('POST', uri)
        ..headers.addAll(_headers())
        ..fields.addAll(fields);
      for (final entry in files.entries) {
        request.files
            .add(await http.MultipartFile.fromPath(entry.key, entry.value));
      }
      return http.Response.fromStream(await _client.send(request));
    });
  }

  /// เรียก cm-api ซึ่งตอบรูปแบบ `{"ok": true, "data": ...}` หรือ
  /// `{"ok": false, "error": {"code", "message", "details"}}` แล้วคืน `data`
  ///
  /// - [token] แนบเป็น `Authorization: Bearer` (ไม่ส่ง = endpoint ที่ไม่ต้อง login)
  /// - error จากเซิร์ฟเวอร์กลายเป็น [AppError] ที่มี `code` และข้อความไทยของเซิร์ฟเวอร์
  ///   401 = [AppErrorKind.notLoggedIn] · 429 มี `retryAfter`
  Future<dynamic> envelope(String method, String url,
      {Object? body, String? token}) async {
    final uri = Uri.parse(url);
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
    final label = '$method ${uri.path.replaceFirst(RegExp(r'^.*/api/v1'), '')}';
    http.Response response;
    try {
      final request = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) request.body = jsonEncode(body);
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
    } catch (error) {
      final appError = AppError.from(error);
      AppLog.w('$label ล้มเหลว: ${appError.kind.name}');
      throw appError;
    }

    return _envelopeResult(label, response);
  }

  /// เรียก cm-api แบบ multipart (ส่งไฟล์) แล้วอ่านผลแบบเดียวกับ [envelope]
  /// [fields] / [files] เป็นรายการคู่ ส่งชื่อซ้ำได้ (เช่น `skills[]`) · files = ชื่อช่อง → path ในเครื่อง
  Future<dynamic> envelopeMultipart(String url,
      {List<MapEntry<String, String>> fields = const [],
      List<MapEntry<String, String>> files = const [],
      String? token}) async {
    final uri = Uri.parse(url);
    final label = 'POST ${uri.path.replaceFirst(RegExp(r'^.*/api/v1'), '')}';
    http.Response response;
    try {
      final request = http.MultipartRequest('POST', uri)
        ..headers['Accept'] = 'application/json';
      if (token != null && token.isNotEmpty) request.headers['Authorization'] = 'Bearer $token';
      for (final f in fields) {
        request.files.add(http.MultipartFile.fromString(f.key, f.value));
      }
      for (final f in files) {
        request.files.add(await http.MultipartFile.fromPath(f.key, f.value));
      }
      response = await _client.send(request).then(http.Response.fromStream).timeout(const Duration(seconds: 60));
    } catch (error) {
      final appError = AppError.from(error);
      AppLog.w('$label ล้มเหลว: ${appError.kind.name}');
      throw appError;
    }
    return _envelopeResult(label, response);
  }

  dynamic _envelopeResult(String label, http.Response response) {
    ServerClock.sync(response.headers['date']);
    final status = response.statusCode;
    dynamic json;
    try {
      json = decode(utf8.decode(response.bodyBytes));
    } on AppError {
      json = null;
    }

    if (json is Map && json['ok'] == true) {
      AppLog.d('$label ได้ $status');
      return json['data'];
    }

    final error = (json is Map && json['error'] is Map)
        ? Map<String, dynamic>.from(json['error'] as Map)
        : null;
    if (error == null) {
      AppLog.w('$label ได้ HTTP $status (ไม่ใช่รูปแบบ cm-api)');
      throw AppError(
          status >= 200 && status < 300 ? AppErrorKind.badResponse : AppErrorKind.server,
          statusCode: status,
          cause: response.body);
    }

    final code = error['code']?.toString();
    AppLog.w('$label ได้ HTTP $status $code');
    final retry = int.tryParse(response.headers['retry-after'] ?? '');
    throw AppError(
      status == 401 ? AppErrorKind.notLoggedIn : AppErrorKind.rejected,
      serverMessage: error['message']?.toString(),
      statusCode: status,
      code: code,
      details: error['details'] is Map
          ? Map<String, dynamic>.from(error['details'] as Map)
          : null,
      retryAfter: retry == null ? null : Duration(seconds: retry),
    );
  }

  Uri _uri(String url, Map<String, String>? query) {
    final uri = Uri.parse(url);
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: {...uri.queryParameters, ...query});
  }

  Map<String, String> _headers() => extraHeaders?.call() ?? const {};

  Future<dynamic> _send(
      String method, Uri uri, Future<http.Response> Function() call) async {
    final label = '$method ${uri.path.split('/').last}${_action(uri)}';
    http.Response response;
    try {
      response = await call().timeout(timeout);
    } catch (error) {
      final appError = AppError.from(error);
      AppLog.w('$label ล้มเหลว: ${appError.kind.name}');
      throw appError;
    }

    ServerClock.sync(response.headers['date']);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      AppLog.w('$label ได้ HTTP ${response.statusCode}');
      throw AppError(AppErrorKind.server,
          statusCode: response.statusCode, cause: response.body);
    }

    AppLog.d('$label ได้ ${response.statusCode} (${response.bodyBytes.length} ไบต์)');
    // อ่านเป็น UTF-8 เสมอ PHP บางไฟล์ไม่บอก charset ทำให้ภาษาไทยเพี้ยน
    return decode(utf8.decode(response.bodyBytes, allowMalformed: true));
  }

  String _action(Uri uri) {
    final action = uri.queryParameters['action'];
    return action == null ? '' : '?action=$action';
  }

  /// แปลงข้อความเป็น JSON ตัด BOM และช่องว่างที่ PHP บางไฟล์ส่งติดมา
  /// body ว่างคืน null
  static dynamic decode(String body) {
    var text = body.trim();
    if (text.startsWith('﻿')) text = text.substring(1).trim();
    if (text.isEmpty) return null;
    try {
      return jsonDecode(text);
    } on FormatException catch (error) {
      throw AppError(AppErrorKind.badResponse, cause: error);
    }
  }
}

/// ห่อตัวเชื่อมต่อของ [ApiClient] ให้ทุกคำขอมีเวลารอและตั้งเวลาเซิร์ฟเวอร์ ไม่ปิดตัวเชื่อมต่อที่ใช้ร่วมกัน
class _RawClient extends http.BaseClient {
  _RawClient(this._inner, this._timeout);

  final http.Client _inner;
  final Duration _timeout;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner.send(request).timeout(_timeout);
    ServerClock.sync(response.headers['date']);
    return response;
  }

  @override
  void close() {}
}
