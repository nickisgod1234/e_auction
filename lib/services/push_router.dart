import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/app_log.dart';
import '../main.dart' show navigatorKey;
import '../views/config/config_prod.dart';
import '../views/first_page/auction_page/auction_detail_view_page.dart';
import '../views/first_page/auction_page/my_auctions_page.dart';
import '../views/first_page/auction_page/quantity_reduction_auction_detail_page.dart';
import '../views/first_page/chat_page/chat_page.dart';
import '../views/first_page/coupon_page/my_coupons_page.dart';
import '../views/first_page/my_products_page/my_products_page.dart';
import '../views/first_page/service_page/service_products_page.dart';
import 'product_service.dart';

/// แตะ push แล้วพาไปหน้าที่เกี่ยวข้อง (ข้อ T11 · ขั้น 9 ⚠3)
///
/// ใช้ `data.type` ตามสัญญา push ของ cm-api (`docs/contracts/02-push.md`)
/// เดิมแตะแล้วไม่ไปไหน เพราะไม่มี onMessageOpenedApp และแจ้งเตือนในเครื่องไม่มี payload
class PushRouter {
  PushRouter._();

  /// ตัวช่วยสำหรับ test: แทนการเปิดหน้าจริง
  static void Function(String route, Map<String, String> data)? debugOpen;

  /// payload ของแจ้งเตือนในเครื่องที่สร้างจาก push (JSON ของ data)
  static Future<bool> openPayload(String? payload) async {
    if (payload == null || !payload.startsWith('{')) return false;
    try {
      final map = (jsonDecode(payload) as Map).map((k, v) => MapEntry('$k', '$v'));
      return open(map);
    } catch (_) {
      return false;
    }
  }

  /// เปิดหน้าตาม type · คืน false ถ้าไม่รู้จัก type (ไม่ทำอะไร)
  static Future<bool> open(Map<String, String> data) async {
    final type = data['type'] ?? '';
    final route = switch (type) {
      'chat_message' => 'chat',
      'product_approved' || 'product_rejected' => 'my_products',
      // won ส่งด้วยเมื่อแอดมินประกาศผู้เสนอถัดไป (ผู้ชนะใหม่) · result_restored = แอดมินคืนผลให้ (cm-api 8 ธ.ค. 2026)
      'won' || 'auction_closed' || 'result_cancelled' || 'result_restored' => 'my_auctions',
      // แคมเปญ push ที่แนบประมูลมา → หน้าประมูล · ไม่แนบ = ไม่ต้องไปไหน
      // cm-api ส่ง type = campaign (CampaignSender) · promotion เก็บไว้รองรับชื่อเดิม
      'campaign' || 'promotion' when (data['auction_id'] ?? '').isNotEmpty => 'auction',
      'near_expiry' || 'outbid' || 'reservation_result' => 'auction',
      'technician_message' || 'service_quote' || 'service_awarded' || 'technician_reviewed' => 'service',
      'coupon_received' => 'coupon',
      _ => '',
    };
    if (route.isEmpty) return false;
    if (debugOpen != null) {
      debugOpen!(route, data);
      return true;
    }
    final nav = navigatorKey.currentState;
    if (nav == null) return false;
    switch (route) {
      case 'chat':
        nav.push(MaterialPageRoute(builder: (_) => ChatPage()));
      case 'my_products':
        nav.push(MaterialPageRoute(builder: (_) => const MyProductsPage()));
      case 'my_auctions':
        nav.push(MaterialPageRoute(builder: (_) => MyAuctionsPage()));
      case 'service':
        nav.push(MaterialPageRoute(builder: (_) => const ServiceProductsPage()));
      case 'coupon':
        nav.push(MaterialPageRoute(builder: (_) => const MyCouponsPage()));
      case 'auction':
        return _openAuction(nav, data['auction_id'] ?? '');
    }
    return true;
  }

  static Future<bool> _openAuction(NavigatorState nav, String auctionId) async {
    if (auctionId.isEmpty) return false;
    final service = ProductService(baseUrl: Config.apiUrlAuction);
    final raw = await service.getAuctionProductById(auctionId);
    if (raw == null) {
      AppLog.w('เปิดประมูลจากแจ้งเตือนไม่ได้: ไม่พบรายการ');
      return false;
    }
    final data = service.convertToAppFormat(raw);
    final isAS03 = (data['quotation_type_code'] ?? raw['quotation_type_code']) == 'AS03';
    nav.push(MaterialPageRoute(
      builder: (_) => isAS03
          ? QuantityReductionAuctionDetailPage(auctionData: data)
          : AuctionDetailViewPage(auctionData: data),
    ));
    return true;
  }
}
