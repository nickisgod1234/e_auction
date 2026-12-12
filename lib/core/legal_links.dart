import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_log.dart';

/// ที่อยู่หน้ากฎหมายสาธารณะของ BidDee (หน้าเว็บของ cm-api ไม่ต้อง login)
///
/// - ค่าเริ่มต้นชี้หน้าบนเซิร์ฟเวอร์ตัวจริง (ข้อความกฎหมายมีชุดเดียว ใช้ทั้ง build dev และตัวจริง)
/// - ถ้า `GET /core/consents` ส่งช่อง `url` ของเอกสารมา จะใช้ค่านั้นก่อน ([remember])
class LegalLinks {
  LegalLinks._();

  static const String termsDefault = 'https://www.cm-mecustomers.com/cm-api/legal/terms';
  static const String privacyDefault = 'https://www.cm-mecustomers.com/cm-api/legal/privacy';
  static const String deleteAccountDefault = 'https://www.cm-mecustomers.com/cm-api/legal/delete-account';

  /// รหัสเอกสารตรงกับ `document` ของ `/core/consents`
  static const String terms = 'terms';
  static const String privacy = 'privacy_policy';
  static const String deleteAccount = 'delete_account';

  static const Map<String, String> _defaults = {
    terms: termsDefault,
    privacy: privacyDefault,
    deleteAccount: deleteAccountDefault,
  };

  static final Map<String, String> _fromServer = {};

  /// ชื่อเอกสารภาษาไทย (ใช้บนปุ่ม/เมนู)
  static const Map<String, String> labels = {
    terms: 'ข้อตกลงการใช้งาน',
    privacy: 'นโยบายความเป็นส่วนตัว',
    deleteAccount: 'วิธีขอลบบัญชีและข้อมูล',
  };

  /// จำที่อยู่ที่เซิร์ฟเวอร์ส่งมา (รับเฉพาะ https เพื่อไม่ให้เปิดลิงก์แปลกๆ)
  static void remember(String document, Object? url) {
    final value = '${url ?? ''}'.trim();
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;
    _fromServer[document] = value;
  }

  /// ล้างค่าจากเซิร์ฟเวอร์ (ใช้ใน test)
  static void reset() => _fromServer.clear();

  /// ที่อยู่ของเอกสาร: ค่าจากเซิร์ฟเวอร์ก่อน ไม่มีใช้ค่าเริ่มต้น
  static String urlFor(String document) => _fromServer[document] ?? _defaults[document] ?? privacyDefault;

  /// เปิดหน้าเอกสารในเบราว์เซอร์ · เปิดไม่ได้แสดงข้อความบอกผู้ใช้
  static Future<void> open(BuildContext context, String document) async {
    final url = urlFor(document);
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (error) {
      AppLog.w('เปิดหน้า $document ไม่ได้: $error');
    }
    if (!ok && context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('เปิดหน้า${labels[document] ?? 'เอกสาร'}ไม่ได้ ลองใหม่อีกครั้ง หรือเปิด $url ในเบราว์เซอร์')),
      );
    }
  }
}
