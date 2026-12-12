import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_error.dart';
import '../core/app_log.dart';
import '../core/cm_api.dart';
import '../core/legal_links.dart';
import 'auth_service/cm_auth_service.dart';

/// ความยินยอม PDPA (ข้อ S8)
///
/// - ใช้ cm-api: เก็บบนเซิร์ฟเวอร์ (`GET/POST /core/consents`) พร้อมรุ่นข้อความ
///   เปลี่ยนเครื่องหรือลงแอปใหม่ก็ไม่ต้องตอบซ้ำ และถ้าบริษัทออกข้อความรุ่นใหม่ เซิร์ฟเวอร์จะให้ถามใหม่
/// - ทางเดิม (ไม่มี cm-api): เก็บในเครื่องที่ `userConsent` เหมือนเดิม
/// - ส่งขึ้นเซิร์ฟเวอร์ไม่ได้ (เน็ตหลุด) จำไว้ในเครื่องแล้วส่งใหม่รอบหน้า ผู้ใช้ไม่ต้องกดซ้ำ
class ConsentService {
  const ConsentService();

  /// เอกสารที่ต้องยอมรับก่อนใช้แอป (marketing เป็นตัวเลือก เปิด/ปิดเองในหน้าตั้งค่า [setMarketing])
  static const required = ['privacy_policy', 'terms'];

  static const _localKey = 'userConsent';
  static const _pendingKey = 'consent_pending';

  /// ต้องแสดงป๊อปอัป PDPA ไหม
  Future<bool> needsConsent() async {
    final prefs = await SharedPreferences.getInstance();
    if (!CmApi.enabled) return !(prefs.getBool(_localKey) ?? false);

    await _sendPending(prefs);
    if (prefs.getString(_pendingKey) != null) return false; // ยอมรับแล้ว รอส่งขึ้นเซิร์ฟเวอร์
    try {
      final docs = await _requiredDocs();
      final needs = docs.any((d) => d['needs_action'] == true);
      pendingSummaries = [
        for (final d in docs)
          if (d['needs_action'] == true && '${d['summary'] ?? ''}'.trim().isNotEmpty) '${d['summary']}'.trim(),
      ];
      await prefs.setBool(_localKey, !needs);
      return needs;
    } on AppError catch (error) {
      // ถามเซิร์ฟเวอร์ไม่ได้ ใช้คำตอบล่าสุดในเครื่อง ไม่กันผู้ใช้ออกจากแอปเพราะเน็ต
      AppLog.w('อ่าน PDPA จากเซิร์ฟเวอร์ไม่ได้ ใช้ค่าในเครื่อง: ${error.kind.name}');
      return !(prefs.getBool(_localKey) ?? false);
    }
  }

  /// ผู้ใช้กดยอมรับ
  Future<void> accept() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_localKey, true);
    if (!CmApi.enabled) return;

    Map<String, String> versions;
    try {
      versions = {
        for (final d in await _requiredDocs())
          if (d['needs_action'] == true) d['document'].toString(): d['current_version'].toString(),
      };
    } on AppError {
      versions = {for (final doc in required) doc: ''}; // รุ่นว่าง = ให้ส่งรุ่นปัจจุบันตอนส่งใหม่
    }
    await prefs.setString(_pendingKey, jsonEncode(versions));
    await _sendPending(prefs);
  }

  /// ผู้ใช้กดไม่ยอมรับ: บันทึกบนเซิร์ฟเวอร์ (ถ้าได้) แล้วออกจากระบบจริง
  Future<void> decline() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_localKey, false);
    await prefs.remove(_pendingKey);
    if (CmApi.enabled) {
      try {
        for (final d in await _requiredDocs()) {
          await CmApi.call('POST', '/core/consents', body: {
            'document': d['document'],
            'version': d['current_version'],
            'accepted': false,
          });
        }
      } on AppError catch (error) {
        AppLog.w('บันทึกการไม่ยอมรับ PDPA ไม่สำเร็จ: ${error.kind.name}');
      }
    }
    await const CmAuthService().signOut();
  }

  /// รับข่าวสาร/โปรโมชัน (marketing · opt-out ตั้งแต่ 8 ธ.ค. 2026: เงื่อนไขในข้อตกลงการใช้งานรุ่น 1.1 กดปิดเองได้)
  /// ค่าในเครื่องที่บันทึกตอน login และทุกครั้งที่เปิดแอป (GET /biddee/me) · ไม่เคยได้ค่าถือว่ารับ (ค่าเริ่มต้นของเซิร์ฟเวอร์)
  Future<bool> marketingOptIn() async =>
      (await SharedPreferences.getInstance()).getBool(CmAuthService.marketingOptInKey) ?? true;

  /// ข้อความสรุปของเอกสารที่ต้องถามใหม่ (จาก `summary` ของ `GET /core/consents` ครั้งล่าสุดที่ [needsConsent] ถาม)
  /// เช่น ข้อตกลงรุ่น 1.1 ที่มีเงื่อนไขรับข่าวสารและวิธีปิด · ทางเดิม/ถามไม่ได้ = ว่าง
  static List<String> pendingSummaries = const [];

  /// เปิด/ปิดรับข่าวสาร (PUT /biddee/me/marketing) · เซิร์ฟเวอร์เก็บประวัติใน core.consents
  /// ไม่สำเร็จโยน [AppError] (หน้าจอคืนสวิตช์เป็นค่าเดิม)
  Future<bool> setMarketing(bool optIn) async {
    final data = await CmApi.call('PUT', '/biddee/me/marketing', body: {'opt_in': optIn});
    final value = data is Map ? data['marketing_opt_in'] == true : optIn;
    await (await SharedPreferences.getInstance()).setBool(CmAuthService.marketingOptInKey, value);
    return value;
  }

  Future<List<Map<String, dynamic>>> _requiredDocs() async {
    final data = await CmApi.call('GET', '/core/consents');
    if (data is! List) throw const AppError(AppErrorKind.badResponse);
    final docs = data.whereType<Map>().map((d) => Map<String, dynamic>.from(d)).toList();
    // เซิร์ฟเวอร์ส่งที่อยู่ฉบับเต็มมา (ช่อง url) ใช้แทนค่าเริ่มต้นในแอป
    for (final d in docs) {
      LegalLinks.remember('${d['document']}', d['url']);
    }
    return docs.where((d) => required.contains(d['document'])).toList();
  }

  /// ส่งการยอมรับที่ค้างอยู่ ส่งครบแล้วลบออก
  Future<void> _sendPending(SharedPreferences prefs) async {
    final raw = prefs.getString(_pendingKey);
    if (raw == null) return;
    try {
      final pending = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      if (pending.values.any((v) => v.toString().isEmpty)) {
        final current = {for (final d in await _requiredDocs()) d['document']: d['current_version']};
        pending.updateAll((doc, v) => v.toString().isEmpty ? current[doc] ?? '1.0' : v);
      }
      for (final e in pending.entries) {
        await CmApi.call('POST', '/core/consents',
            body: {'document': e.key, 'version': e.value, 'accepted': true});
      }
      await prefs.remove(_pendingKey);
    } on AppError catch (error) {
      AppLog.w('ส่งการยอมรับ PDPA ไม่สำเร็จ เก็บไว้ส่งรอบหน้า: ${error.kind.name}');
    } on FormatException {
      await prefs.remove(_pendingKey);
    }
  }
}
