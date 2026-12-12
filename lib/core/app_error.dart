import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

/// ประเภทของปัญหาที่ผู้ใช้เจอ ใช้เลือกข้อความและตัดสินว่าควรมีปุ่มลองใหม่หรือไม่
enum AppErrorKind {
  /// ไม่มีเน็ต หรือต่อเซิร์ฟเวอร์ไม่ได้
  noInternet,

  /// รอนานเกินเวลาที่กำหนด
  timeout,

  /// เซิร์ฟเวอร์ตอบกลับเป็น error (HTTP 4xx/5xx)
  server,

  /// เซิร์ฟเวอร์ตอบมา แต่อ่านข้อมูลไม่ได้ หรือรูปแบบไม่ตรง
  badResponse,

  /// เซิร์ฟเวอร์ตอบว่าทำไม่สำเร็จ พร้อมเหตุผลที่ควรแสดงให้ผู้ใช้เห็น
  rejected,

  /// ยังไม่ได้เข้าสู่ระบบ
  notLoggedIn,

  /// ปัญหาอื่นที่ไม่รู้สาเหตุ
  unknown,
}

/// error กลางของแอป (ข้อ T4, F2) ทุก service โยนตัวนี้แทน Exception ดิบ
/// หน้าจอจึงแสดงข้อความที่ผู้ใช้อ่านเข้าใจได้แบบเดียวกันทั้งแอป
class AppError implements Exception {
  const AppError(this.kind,
      {this.serverMessage,
      this.statusCode,
      this.cause,
      this.code,
      this.details,
      this.retryAfter});

  final AppErrorKind kind;

  /// ข้อความจากเซิร์ฟเวอร์ (ใช้กับ [AppErrorKind.rejected])
  final String? serverMessage;

  /// HTTP status (ใช้กับ [AppErrorKind.server])
  final int? statusCode;

  /// error ต้นทาง เก็บไว้ให้ log และ Crashlytics ไม่แสดงให้ผู้ใช้เห็น
  final Object? cause;

  /// รหัส error จาก cm-api เช่น `OTP_INVALID` `ACCOUNT_DELETED` ใช้ตัดสินว่าหน้าจอจะทำอะไรต่อ
  final String? code;

  /// รายละเอียดเพิ่มจาก cm-api เช่น `attempts_left` หรือ error ของแต่ละช่อง
  final Map<String, dynamic>? details;

  /// ต้องรอนานเท่าไรก่อนลองใหม่ (จาก header Retry-After เมื่อขอถี่เกิน)
  final Duration? retryAfter;

  /// แปลง error อะไรก็ได้ให้เป็น [AppError]
  factory AppError.from(Object error) {
    if (error is AppError) return error;
    if (error is TimeoutException) {
      return AppError(AppErrorKind.timeout, cause: error);
    }
    if (error is SocketException || error is HandshakeException) {
      return AppError(AppErrorKind.noInternet, cause: error);
    }
    if (error is FormatException) {
      return AppError(AppErrorKind.badResponse, cause: error);
    }
    final text = error.toString();
    // ข้อความจากแพ็กเกจ http เมื่อต่อเซิร์ฟเวอร์ไม่ได้ (ไม่ได้เป็น SocketException เสมอ)
    if (text.contains('ClientException') || text.contains('Failed host lookup')) {
      return AppError(AppErrorKind.noInternet, cause: error);
    }
    return AppError(AppErrorKind.unknown, cause: error);
  }

  /// ข้อความภาษาไทยสำหรับแสดงให้ผู้ใช้
  String get message {
    switch (kind) {
      case AppErrorKind.noInternet:
        return 'เชื่อมต่ออินเทอร์เน็ตไม่ได้ ตรวจสอบเน็ตแล้วลองใหม่';
      case AppErrorKind.timeout:
        return 'เซิร์ฟเวอร์ตอบช้าเกินไป ลองใหม่อีกครั้ง';
      case AppErrorKind.server:
        return 'เซิร์ฟเวอร์ขัดข้อง (รหัส ${statusCode ?? '-'}) ลองใหม่ภายหลัง';
      case AppErrorKind.badResponse:
        return 'ข้อมูลจากเซิร์ฟเวอร์ไม่ถูกต้อง ลองใหม่ภายหลัง';
      case AppErrorKind.rejected:
        final text = serverMessage?.trim();
        return (text == null || text.isEmpty) ? (_fallbackByCode[code] ?? 'ทำรายการไม่สำเร็จ') : text;
      case AppErrorKind.notLoggedIn:
        final text = serverMessage?.trim();
        return (text == null || text.isEmpty) ? 'กรุณาเข้าสู่ระบบก่อน' : text;
      case AppErrorKind.unknown:
        return 'เกิดข้อผิดพลาด ลองใหม่อีกครั้ง';
    }
  }

  /// ข้อความสำรองเมื่อเซิร์ฟเวอร์ไม่ส่ง message มา (ปกติแสดง message ของเซิร์ฟเวอร์)
  static const Map<String?, String> _fallbackByCode = {
    'PIN_INVALID': 'เบอร์โทรหรือ PIN ไม่ถูกต้อง',
    'PIN_LOCKED': 'กรอก PIN ผิดหลายครั้ง บัญชีถูกล็อกชั่วคราว กด "ลืม PIN" เพื่อปลดล็อก',
    'OTP_RESEND_COOLDOWN': 'เพิ่งส่งรหัสไป รอสักครู่แล้วค่อยขอใหม่',
    'OTP_DAILY_LIMIT': 'ขอรหัส OTP ครบจำนวนของวันนี้แล้ว ลองใหม่พรุ่งนี้',
    'SMS_PAUSED': 'ระบบส่ง SMS ปิดชั่วคราว ลองใหม่ภายหลัง',
    'SMS_SEND_FAILED': 'ส่ง SMS ไม่สำเร็จ ลองใหม่อีกครั้ง',
    'TOO_MANY_REQUESTS': 'ทำรายการถี่เกินไป รอสักครู่แล้วลองใหม่',
    'EMAIL_CODE_INVALID': 'รหัสจากอีเมลไม่ถูกต้อง',
    'EMAIL_CODE_EXPIRED': 'รหัสจากอีเมลหมดอายุแล้ว',
    'EMAIL_CODE_TOO_MANY_ATTEMPTS': 'กรอกรหัสผิดหลายครั้ง กรุณาขอรหัสใหม่',
    'EMAIL_CODE_COOLDOWN': 'เพิ่งส่งรหัสไป รอสักครู่แล้วค่อยขอใหม่',
    'EMAIL_CODE_DAILY_LIMIT': 'ขอรหัสทางอีเมลครบจำนวนของวันนี้แล้ว ลองใหม่พรุ่งนี้',
    'EMAIL_SEND_FAILED': 'ส่งอีเมลไม่สำเร็จ ลองใหม่อีกครั้ง',
    'EMAIL_TAKEN': 'อีเมลนี้ถูกใช้กับบัญชีอื่นแล้ว',
    'EMAIL_ALREADY_VERIFIED': 'อีเมลนี้ยืนยันแล้ว',
    'CAMPAIGN_LOCKED': 'แคมเปญนี้ส่งแล้วหรือยกเลิกแล้ว แก้ไม่ได้',
    'CAMPAIGN_NOT_SCHEDULED': 'แคมเปญนี้ไม่ได้ตั้งเวลาไว้',
    'VERSION_MIN_ABOVE_LATEST': 'เวอร์ชันขั้นต่ำต้องไม่สูงกว่าเวอร์ชันล่าสุด',
    'SUPERADMIN_REQUIRED': 'คำสั่งนี้ทำได้เฉพาะ superadmin',
    'EMAIL_ONLY_LOGIN': 'ลบอีเมลไม่ได้ เพราะเป็นทางเข้าสู่ระบบทางเดียวของบัญชีนี้',
  };

  /// ต้องรอนานเท่าไรก่อนลองใหม่: `details.retry_after` (วินาที) ก่อน แล้วค่อย header Retry-After
  Duration? get waitFor {
    final seconds = details?['retry_after'];
    if (seconds is num && seconds > 0) return Duration(seconds: seconds.toInt());
    return retryAfter;
  }

  /// จำนวนครั้งที่ยังกรอกผิดได้ (`details.attempts_left`) ไม่มีคืน null
  int? get attemptsLeft {
    final left = details?['attempts_left'];
    return left is num ? left.toInt() : null;
  }

  /// ข้อความแรกของช่องที่ผิด (`details.<field>[0]`) เช่น `pin` `current_pin`
  String? fieldError(String field) {
    final value = details?[field];
    if (value is List && value.isNotEmpty) return value.first?.toString();
    if (value is String && value.isNotEmpty) return value;
    return null;
  }

  /// ปัญหาที่ลองใหม่แล้วมีโอกาสสำเร็จ ใช้ตัดสินว่าจะแสดงปุ่ม "ลองใหม่" หรือไม่
  bool get canRetry =>
      kind == AppErrorKind.noInternet ||
      kind == AppErrorKind.timeout ||
      kind == AppErrorKind.server ||
      kind == AppErrorKind.unknown;

  @override
  String toString() =>
      'AppError($kind${code != null ? ', $code' : ''}${statusCode != null ? ', $statusCode' : ''}${cause != null ? ', $cause' : ''})';
}

/// แสดงข้อความ error ด้านล่างจอ พร้อมปุ่ม "ลองใหม่" ถ้าส่ง [onRetry] มาและลองใหม่ได้
void showAppError(BuildContext context, Object error, {VoidCallback? onRetry}) {
  final appError = AppError.from(error);
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(appError.message),
      action: (onRetry != null && appError.canRetry)
          ? SnackBarAction(label: 'ลองใหม่', onPressed: onRetry)
          : null,
    ));
}
