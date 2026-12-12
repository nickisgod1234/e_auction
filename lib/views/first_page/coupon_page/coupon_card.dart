import 'package:e_auction/models/coupon_model.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/utils/format.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// ข้อความส่วนลด เช่น "ลด 10%" หรือ "ลด ฿100"
String couponDiscountText(Coupon c) {
  if (c.discountPercent != null) {
    final p = c.discountPercent!;
    return 'ลด ${p == p.roundToDouble() ? p.toInt() : p}%';
  }
  if (c.discountAmount != null) return 'ลด ${Format.formatCurrency(c.discountAmount)}';
  return 'ส่วนลด';
}

/// วันที่แบบ วว/ดด/ปปปป
String couponDate(DateTime? d) => d == null ? '-' : DateFormat('dd/MM/yyyy').format(d);

/// การ์ดคูปองหนึ่งใบ (หน้าคูปองของฉัน) · ใช้ได้ = สีปุ่มหลักของธีม · ใช้แล้ว/หมดอายุ = พื้นรองสีเทาของธีม พร้อมประวัติการใช้
class CouponCard extends StatelessWidget {
  const CouponCard({super.key, required this.coupon, this.onTap});

  final Coupon coupon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = coupon;
    final active = c.canUse;
    final bp = context.bp;
    final fg = active ? bp.onPrimary : bp.text;
    final sub = active ? bp.onPrimary.withValues(alpha: 0.75) : bp.muted;
    return Card(
      key: ValueKey('coupon-${c.code}'),
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: active
              ? bp.buttonDecoration().copyWith(borderRadius: BorderRadius.zero)
              : BoxDecoration(color: bp.surfaceAlt),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.local_offer, color: fg, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  // ชื่อคูปองขึ้นได้ 2 บรรทัด (เดิม 1 บรรทัดถูกตัดบนจอแคบ)
                  child: Text(c.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: fg)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: active ? bp.onPrimary.withValues(alpha: 0.18) : bp.line,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(c.statusText,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: active ? bp.onPrimary : bp.muted)),
                ),
              ]),
              const SizedBox(height: 10),
              Text(couponDiscountText(c), style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: fg)),
              const SizedBox(height: 4),
              Text(
                [
                  if (c.maxDiscountAmount != null) 'สูงสุด ${Format.formatCurrency(c.maxDiscountAmount)}',
                  if ((c.minPurchaseAmount ?? 0) > 0) 'ขั้นต่ำ ${Format.formatCurrency(c.minPurchaseAmount)}',
                ].join(' · '),
                style: TextStyle(fontSize: 12, color: sub),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Text(c.code, style: TextStyle(fontSize: 13, letterSpacing: 1.5, color: sub)),
                const Spacer(),
                Text(_footer(c), style: TextStyle(fontSize: 12, color: sub)),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  /// บรรทัดล่าง: ใช้แล้ว = วันที่ใช้และส่วนลดที่ได้ (ประวัติ) · อื่นๆ = วันหมดอายุ
  static String _footer(Coupon c) {
    if (c.isUsed) {
      final saved = c.usedDiscount == null ? '' : ' · ลด ${Format.formatCurrency(c.usedDiscount)}';
      return 'ใช้เมื่อ ${couponDate(c.usedAt)}$saved';
    }
    if (c.isCancelled) return 'ยกเลิกแล้ว';
    return 'ใช้ได้ถึง ${couponDate(c.expiresAt)}';
  }
}
