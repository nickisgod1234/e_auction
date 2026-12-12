// ของปลอมสำหรับ flow test: backend ปลอม และสิทธิ์แจ้งเตือนของเครื่องปลอม
// ไม่มีคำขอไหนออกไปเซิร์ฟเวอร์จริง (production) ได้

import 'dart:convert';

import 'package:e_auction/services/notification_permission.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:e_auction/core/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// backend ปลอม: จับคู่ URL ด้วยข้อความบางส่วน แล้วตอบ JSON ที่ตั้งไว้
/// URL ที่ไม่ได้ตั้งไว้ตอบรายการว่าง และจดไว้ใน [unknown] ให้เห็นว่าหน้าจอเรียกอะไรบ้าง
class FakeBackend {
  final Map<String, Object> routes = {};
  final List<String> calls = [];
  /// body ของแต่ละคำขอ เรียงตรงกับ [calls]
  final List<String> bodies = [];
  final List<String> unknown = [];

  http.Client client() => MockClient((req) async {
        final url = req.url.toString();
        calls.add('${req.method} $url');
        bodies.add(req.body);
        for (final e in routes.entries) {
          if (url.contains(e.key)) {
            final value = e.value;
            if (value is FakeReply) return value.toResponse();
            return http.Response(jsonEncode(value), 200,
                headers: {'content-type': 'application/json; charset=utf-8'});
          }
        }
        unknown.add(url);
        return http.Response('[]', 200, headers: {'content-type': 'application/json'});
      });

  /// รัน [body] โดยให้ `http.get/post` และ `http.Client()` ทุกตัวในแอปวิ่งมาที่ backend ปลอม
  /// (ส่วนที่ใช้ HttpClient ของ dart:io เอง flutter test ตอบ 400 ให้อยู่แล้ว ไม่ออกเน็ต)
  /// และให้ [ApiClient.instance] (ตัวเชื่อมต่อกลาง) วิ่งมาที่ backend ปลอมด้วย คืนค่าเดิมเมื่อจบ
  Future<T> run<T>(Future<T> Function() body) async {
    final saved = ApiClient.instance;
    ApiClient.instance = ApiClient(client: client());
    try {
      return await http.runWithClient(body, client);
    } finally {
      ApiClient.instance = saved;
    }
  }
}

/// คำตอบปลอมที่กำหนด HTTP status และ header ได้ (เช่น 401, 429 + Retry-After)
/// [offline] = ทำเหมือนต่อเซิร์ฟเวอร์ไม่ได้
class FakeReply {
  const FakeReply(this.status, this.body, {this.headers = const {}, this.offline = false});
  const FakeReply.offline()
      : status = 0,
        body = null,
        headers = const {},
        offline = true;

  final int status;
  final Object? body;
  final Map<String, String> headers;
  final bool offline;

  http.Response toResponse() {
    if (offline) throw http.ClientException('Failed host lookup (จำลองเน็ตหลุด)');
    return http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8', ...headers});
  }
}

/// สิทธิ์แจ้งเตือนของเครื่องปลอม: ตั้งได้ว่าตอนนี้เป็นอะไร และผู้ใช้จะตอบป๊อปอัปว่าอะไร
class FakePermissionPlatform implements PermissionPlatform {
  FakePermissionPlatform(this.current, {this.answer = AuthorizationStatus.authorized});

  AuthorizationStatus current;
  AuthorizationStatus answer;
  int asked = 0;
  int opened = 0;

  @override
  Future<AuthorizationStatus> read() async => current;

  @override
  Future<AuthorizationStatus> ask() async {
    asked++;
    current = answer;
    return answer;
  }

  @override
  Future<void> openSettings() async => opened++;
}

/// ผู้ใช้ที่ login แล้ว (ผ่าน PDPA แล้ว) · [extra] = ค่าเพิ่ม เช่น เคยถามสิทธิ์แล้ว
void seedLoggedInUser([Map<String, Object> extra = const {}]) {
  SharedPreferences.setMockInitialValues({
    'phone_number': '0812345678',
    'token_otp': 'test-token',
    'id': 'FLOW_TEST_USER',
    'name': 'ผู้ทดสอบ',
    'userConsent': true,
    ...extra,
  });
}

/// ใส่สิทธิ์ของเครื่องปลอมให้ทั้งแอปใช้
FakePermissionPlatform useFakePermission(AuthorizationStatus current,
    {AuthorizationStatus answer = AuthorizationStatus.authorized}) {
  final fake = FakePermissionPlatform(current, answer: answer);
  NotificationPermission.instance = NotificationPermission(platform: fake);
  return fake;
}

/// ตัวเชื่อมต่อปลอมที่ตอบตามฟังก์ชัน (ใช้เมื่อคำตอบต้องเปลี่ยนตามสถานะ เช่น เน็ตหลุดแล้วกลับมา)
http.Client FakeBackendClient(FakeReply Function(String method, String url, String body) handler) =>
    MockClient((req) async => handler(req.method, req.url.toString(), req.body).toResponse());
