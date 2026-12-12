import 'dart:math' as math;
import 'package:flutter/widgets.dart' show WidgetsBinding;

/// F4: รูปสินค้าที่ผู้ขายอัปโหลดมักใหญ่หลายพันพิกเซล ถ้าถอดรหัสเต็มขนาดจะกินหน่วยความจำมาก
/// จึงให้ถอดรหัสกว้างไม่เกินจอ (พิกเซลจริง) และไม่เกิน [maxPx]
///
/// [logicalWidth] = ความกว้างที่แสดง ใช้ 2 เท่าเผื่อ BoxFit.cover ที่ขยายรูปเกินกรอบ
/// (ไม่ระบุ/ไม่จำกัด = กว้างเต็มจอ)
int imageCacheWidth([double? logicalWidth, int maxPx = 1440]) {
  final views = WidgetsBinding.instance.platformDispatcher.views;
  final view = views.isEmpty ? null : views.first;
  final ratio = view?.devicePixelRatio ?? 3.0;
  final screen = view == null ? 1170.0 : view.physicalSize.width;
  final wanted = (logicalWidth != null && logicalWidth.isFinite && logicalWidth > 0)
      ? math.min(logicalWidth * ratio * 2, screen)
      : screen;
  return math.max(1, math.min(wanted, maxPx.toDouble()).round());
}
