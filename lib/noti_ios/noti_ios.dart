import 'dart:convert';
import 'package:e_auction/core/app_log.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:e_auction/views/config/config_prod.dart';
import 'dart:async';
/// รหัสแจ้งเตือนรายวัน 18:00 ในเครื่อง (ทางเดิม) ใช้ยกเลิกของที่ตั้งไว้จากแอปรุ่นก่อน
const int dailyReminderNotificationId = 2;

/// เตือนรายวันตอน 18:00 ในเครื่อง (ทางเดิมของ ERP) · แตะแล้ว payload announce_winners สั่งประกาศผู้ชนะ
/// ทาง cm-api: แจ้งเตือนมาจากเซิร์ฟเวอร์ (สรุปรายวัน/ใกล้ปิด/ผลประมูลเป็น push) จึงไม่ตั้งในเครื่อง
/// และยกเลิกตัวที่แอปรุ่นก่อนตั้งค้างไว้ (iOS จำเวลาไว้แม้อัปเดตแอป)
Future<void> setupIOSNewAuctionNotification(FlutterLocalNotificationsPlugin plugin) async {
  if (CmApi.enabled) {
    await plugin.cancel(dailyReminderNotificationId);
    return;
  }
  final iOSPlugin = plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
  if (iOSPlugin != null) {
    // ไม่ขอสิทธิ์ตรงนี้ ตั้งเวลาไว้ก่อนได้ ระบบจะแสดงเมื่อผู้ใช้อนุญาตแล้ว (ข้อ N1)

    String newAuctionTitle = 'แจ้งเตือนการประมูล';
    String newAuctionBody = 'อย่าลืมเข้าไปดูการประมูลกันนะคะ';

    final now = DateTime.now();
    var scheduledTime = DateTime(now.year, now.month, now.day, 18, 00); // 18:00
    if (now.isAfter(scheduledTime)) {
      scheduledTime = scheduledTime.add(Duration(days: 1));
    }

    await plugin.zonedSchedule(
        dailyReminderNotificationId,
        newAuctionTitle,
        newAuctionBody,
        tz.TZDateTime.from(scheduledTime, tz.local),
        NotificationDetails(
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            sound: 'default',
            interruptionLevel: InterruptionLevel.active,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
        payload: 'announce_winners', // เพิ่ม payload เพื่อระบุว่าเป็นการประกาศผู้ชนะ
      );
      
    // ส่ง trigger ทันทีเมื่อตั้งเวลาเสร็จ (สำหรับทดสอบ)
    AppLog.d('🔔 SCHEDULED: Setting up notification for ${scheduledTime.toString()}');
    AppLog.d('🔔 SCHEDULED: Will automatically trigger winner announcement at scheduled time');
  }
}



/// ส่งแจ้งเตือนแบบ immediate (สำหรับการประมูลที่กำลังจะหมดเวลา)
Future<void> sendImmediateAuctionNotification(
  FlutterLocalNotificationsPlugin plugin,
  String auctionTitle,
  String message,
  {String? payload}
) async {
  const AndroidNotificationDetails androidPlatformChannelSpecifics =
      AndroidNotificationDetails(
    'auction_channel',
    'การประมูล',
    channelDescription: 'แจ้งเตือนเกี่ยวกับการประมูล',
    importance: Importance.max,
    priority: Priority.high,
    showWhen: true,
  );

  const DarwinNotificationDetails iOSPlatformChannelSpecifics =
      DarwinNotificationDetails(
    presentAlert: true,
    presentBadge: true,
    presentSound: true,
    sound: 'default',
    interruptionLevel: InterruptionLevel.active,
  );

  const NotificationDetails platformChannelSpecifics = NotificationDetails(
    android: androidPlatformChannelSpecifics,
    iOS: iOSPlatformChannelSpecifics,
  );

  await plugin.show(
    100, // ใช้ ID ที่ไม่ซ้ำกับ scheduled notifications
    auctionTitle,
    message,
    platformChannelSpecifics,
    payload: payload,
  );
}

/// ส่งแจ้งเตือนผลการอนุมัติสินค้าที่ผู้ใช้ลงประมูลไว้
///
/// [isApproved] true = อนุมัติแล้ว, false = ไม่ผ่านการอนุมัติ
Future<void> sendProductApprovalNotification(
  FlutterLocalNotificationsPlugin plugin,
  int quotationId,
  String productTitle,
  bool isApproved,
) async {
  final androidPlatformChannelSpecifics = AndroidNotificationDetails(
    'product_approval_channel',
    'ผลอนุมัติสินค้า',
    channelDescription: 'แจ้งผลการอนุมัติสินค้าที่ลงขาย',
    importance: Importance.max,
    priority: Priority.high,
    showWhen: true,
    color: isApproved ? const Color(0xFF4CAF50) : const Color(0xFFF44336),
  );

  const DarwinNotificationDetails iOSPlatformChannelSpecifics =
      DarwinNotificationDetails(
    presentAlert: true,
    presentBadge: true,
    presentSound: true,
    sound: 'default',
    interruptionLevel: InterruptionLevel.active,
  );

  final platformChannelSpecifics = NotificationDetails(
    android: androidPlatformChannelSpecifics,
    iOS: iOSPlatformChannelSpecifics,
  );

  await plugin.show(
    // 3000+ กันชนกับ near_expiry ที่ใช้ช่วง 2000+
    3000 + quotationId % 1000,
    isApproved ? '✅ สินค้าได้รับการอนุมัติ' : '❌ สินค้าไม่ผ่านการอนุมัติ',
    isApproved
        ? 'สินค้า "$productTitle" ผ่านการอนุมัติแล้ว พร้อมเข้าร่วมประมูลตามวันที่กำหนด'
        : 'สินค้า "$productTitle" ไม่ผ่านการอนุมัติ แตะเพื่อดูรายละเอียดจากเจ้าหน้าที่',
    platformChannelSpecifics,
    payload: 'product_approval_$quotationId',
  );
}

/// ลบแจ้งเตือนทั้งหมด
Future<void> cancelAllNotifications(FlutterLocalNotificationsPlugin plugin) async {
  await plugin.cancelAll();
}

/// ลบแจ้งเตือนตาม ID
Future<void> cancelNotification(FlutterLocalNotificationsPlugin plugin, int id) async {
  await plugin.cancel(id);
}

/// ฟังก์ชันใหม่: ประกาศผู้ชนะเมื่อถึงเวลาที่กำหนด
Future<void> announceWinnersAtScheduledTime(FlutterLocalNotificationsPlugin plugin) async {
  // ทาง cm-api: เซิร์ฟเวอร์ปิดประมูลและประกาศผู้ชนะเองทุกนาที (ข้อ B3) แอปไม่ยิง announce_all_winners ของ ERP เดิม
  if (CmApi.enabled) return;
  try {
    AppLog.d('🔔 SCHEDULED: Starting scheduled winner announcement...');
    
    // ประกาศผู้ชนะทุกประมูลที่ปิดแล้ว (เดิมใส่ id=8 ตายตัว จึงประกาศได้แค่ประมูลเดียว)
    final url = Uri.parse('${Config.apiUrlAuction}/${Config.erpCloudmate}/modules/sales/controllers/list_quotation_type_auction_price_controller.php?action=announce_all_winners');
    
    AppLog.d('🔔 SCHEDULED: Sending API call to: $url');
    
    final response = await ApiClient.instance.raw.post(url);
    
    AppLog.d('🔔 SCHEDULED: API Response Status: ${response.statusCode}');
    AppLog.d('🔔 SCHEDULED: API Response Body: ${response.body}');
    
    if (response.statusCode == 200) {
      AppLog.d('🎉 SCHEDULED: Winner announcement API call successful!');
    } else {
      AppLog.w('⚠️ SCHEDULED: Winner announcement API call failed with status: ${response.statusCode}');
    }
    
    AppLog.d('🔔 SCHEDULED: Winner announcement completed');
  } catch (e) {
    AppLog.w('❌ SCHEDULED: Error in scheduled winner announcement: $e');
  }
}

/// ฟังก์ชันใหม่: Background task สำหรับส่ง API call
Future<void> triggerWinnerAnnouncementInBackground() async {
  if (CmApi.enabled) return; // ทาง cm-api: เซิร์ฟเวอร์ประกาศเอง
  try {
    AppLog.d('🔄 BACKGROUND: Starting background winner announcement...');
    
    // ส่ง API call ไปตรงๆ โดยไม่ต้องส่ง body
    final url = Uri.parse('${Config.apiUrlAuction}/${Config.erpCloudmate}/modules/sales/controllers/list_quotation_type_auction_price_controller.php?&action=announce_all_winners');
    
    AppLog.d('🔄 BACKGROUND: Sending API call to: $url');
    
    final response = await ApiClient.instance.raw.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: '{}',
    );
    
    AppLog.d('🔄 BACKGROUND: API Response Status: ${response.statusCode}');
    AppLog.d('🔄 BACKGROUND: API Response Body: ${response.body}');
    
    if (response.statusCode == 200) {
      AppLog.d('🎉 BACKGROUND: Winner announcement API call successful!');
    } else {
      AppLog.w('⚠️ BACKGROUND: Winner announcement API call failed with status: ${response.statusCode}');
    }
  } catch (e) {
    AppLog.w('❌ BACKGROUND: Error in background winner announcement: $e');
  }
}

/// ส่งแจ้งเตือนเมื่อมีการ bid ราคาสำเร็จ (สำหรับทุกคนยกเว้นผู้ที่ bid เอง)
Future<void> sendBidSuccessNotification(
  FlutterLocalNotificationsPlugin plugin,
  String productTitle,
  String latestPrice,
  String bidderName,
) async {
  try {
    AppLog.d('🔔 BID_SUCCESS: Starting bid success notification...');
    AppLog.d('🔔 BID_SUCCESS: Product: $productTitle');
    AppLog.d('🔔 BID_SUCCESS: Latest Price: $latestPrice');
    AppLog.d('🔔 BID_SUCCESS: Bidder: $bidderName');
    
    const AndroidNotificationDetails androidPlatformChannelSpecifics =
        AndroidNotificationDetails(
      'bid_success_channel',
      'มีผู้เสนอราคา',
      channelDescription: 'แจ้งเตือนเมื่อมีผู้เสนอราคาสำเร็จ',
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      color: Color(0xFF2196F3), // สีน้ำเงินสำหรับการ bid สำเร็จ
    );

    const DarwinNotificationDetails iOSPlatformChannelSpecifics =
        DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: 'default',
      interruptionLevel: InterruptionLevel.active,
    );

    const NotificationDetails platformChannelSpecifics = NotificationDetails(
      android: androidPlatformChannelSpecifics,
      iOS: iOSPlatformChannelSpecifics,
    );

    await plugin.show(
      103, // ใช้ ID ที่ไม่ซ้ำกับ notifications อื่นๆ
      '💰 มีการประมูลใหม่!',
      'สินค้า "$productTitle" ถูกประมูลในราคา $latestPrice',
      platformChannelSpecifics,
      payload: 'bid_success_auction',
    );
    
    AppLog.d('🎉 BID_SUCCESS: Notification sent successfully!');
  } catch (e) {
    AppLog.w('❌ BID_SUCCESS: Error sending notification: $e');
  }
}

/// ทางเดิม: ตั้ง timer สั่งประกาศผู้ชนะทุกวันเวลา 18:00 (ทาง cm-api ไม่เรียก เซิร์ฟเวอร์ประกาศเอง)
Future<void> setupBackgroundWinnerAnnouncement() async {
  try {
    AppLog.d('🔄 BACKGROUND: Setting up background winner announcement...');
    
    // คำนวณเวลาถัดไปที่จะเป็น 18:00
    final now = DateTime.now();
    var nextScheduledTime = DateTime(now.year, now.month, now.day, 18, 00); // 18:00
    
    if (now.isAfter(nextScheduledTime)) {
      nextScheduledTime = nextScheduledTime.add(Duration(days: 1));
    }
    
    final delay = nextScheduledTime.difference(now);
    
    AppLog.d('🔄 BACKGROUND: Next scheduled time: ${nextScheduledTime.toString()}');
    AppLog.d('🔄 BACKGROUND: Delay: ${delay.inSeconds} seconds');
    
    // ตั้ง timer สำหรับส่ง trigger
    Timer(delay, () async {
      AppLog.d('🔄 BACKGROUND: Timer triggered at ${DateTime.now().toString()}');
      await triggerWinnerAnnouncementInBackground();
      
      // ตั้ง timer สำหรับวันถัดไป
      Timer(Duration(days: 1), () {
        setupBackgroundWinnerAnnouncement();
      });
    });
    
  } catch (e) {
    AppLog.w('❌ BACKGROUND: Error setting up background task: $e');
  }
}

Future<void> checkAndNotifyExpiredAuctions(FlutterLocalNotificationsPlugin plugin) async {
  if (CmApi.enabled) return; // ทาง cm-api: แจ้งผลด้วย push จากเซิร์ฟเวอร์
  final url = Uri.parse('${Config.apiUrlAuction}/${Config.erpCloudmate}/modules/sales/controllers/auction_expiry_controller.php?action=expired');
  AppLog.d('[Workmanager] เริ่มตรวจสอบสินค้าหมดเวลา...');
  try {
    final response = await ApiClient.instance.raw.get(url);
    AppLog.d('[Workmanager] API Response Status: ${response.statusCode}');
    AppLog.d('[Workmanager] API Response Body: ${response.body}');
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      if (data['status'] == 'success' && data['data'] != null && data['data']['auctions'] != null) {
        final auctions = data['data']['auctions'] as List;
        AppLog.d('[Workmanager] พบสินค้าหมดเวลา ${auctions.length} รายการ');
        for (final auction in auctions) {
          AppLog.d('[Workmanager] ตรวจสอบ auction: ${auction['short_text']} (noti=${auction['noti']})');
          if (auction['noti'] == "0") {
            AppLog.d('[Workmanager] -> แจ้งเตือน: ${auction['short_text']}');
            await sendImmediateAuctionNotification(
              plugin,
              'หมดเวลาประมูล: ${auction['short_text']}',
              auction['expired_text'] ?? 'หมดเวลาแล้ว',
              payload: 'expired_auction_${auction['quotation_more_information_id']}',
            );
            // TODO: อัพเดท noti=1 ฝั่ง server ถ้ามี endpoint
          }
        }
      } else {
        AppLog.d('[Workmanager] ไม่พบข้อมูล auction ที่หมดเวลา');
      }
    } else {
      AppLog.w('[Workmanager] API Error: ${response.statusCode}');
    }
  } catch (e) {
    AppLog.w('[Workmanager] Error: $e');
  }
}





