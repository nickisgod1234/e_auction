// หน้าประมูลของฉัน: dialog ชำระเงิน/กรอกที่อยู่ผู้ชนะ และช่องกรอกที่ใช้ร่วม (การ์ดรายการอยู่ใน my_auctions_widgets.dart)
import 'package:flutter/material.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/core/app_error.dart';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:e_auction/services/auth_service/auth_service.dart';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:e_auction/utils/format.dart';
import 'package:e_auction/utils/regexvalidator.dart';
import 'package:flutter/services.dart';

part 'my_auctions_dialogs/payment_dialog.dart';
part 'my_auctions_dialogs/form_fields.dart';
part 'my_auctions_dialogs/address_dropdowns.dart';

class AuctionDialogs {
  static void showPaymentDialog(
      BuildContext context, Map<String, dynamic> auction) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return PaymentDialogContent(auction: auction);
      },
    );
  }

  static void showWinnerInfoDialog(
    BuildContext context,
    Map<String, dynamic> auction,
    Map<String, TextEditingController> controllers,
    Future<void> Function() saveWinnerInfoToServer,
    bool Function() validateForm,
    void Function(String) showValidationError,
  ) async {
    await _loadWinnerInfo(controllers);
    final formKey = GlobalKey<FormState>();
    final hasInfo = await _hasWinnerInfo(controllers);
    if (!context.mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Row(
                children: [
                  Icon(hasInfo ? Icons.edit : Icons.emoji_events,
                      color: hasInfo ? context.bp.primary : Colors.green, size: 24),
                  const SizedBox(width: 8),
                  Text(hasInfo ? 'แก้ไขข้อมูลผู้ชนะ' : 'ข้อมูลผู้ชนะการประมูล'),
                ],
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Winner notification
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: hasInfo
                              ? context.bp.primary.withOpacity(0.1)
                              : Colors.green.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: hasInfo
                                  ? context.bp.primary.withOpacity(0.3)
                                  : Colors.green.withOpacity(0.3)),
                        ),
                        child: Row(
                          children: [
                            Icon(hasInfo ? Icons.edit : Icons.celebration,
                                color: hasInfo ? context.bp.primary : Colors.green,
                                size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                hasInfo
                                    ? 'แก้ไขข้อมูลสำหรับการประมูล ${auction['title']}'
                                    : 'ยินดีด้วย! คุณชนะการประมูล ${auction['title']}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: hasInfo ? context.bp.primary : Colors.green,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Auction info
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: context.bp.bg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            InfoRowWidget(
                              label: 'เลขที่ประมูล',
                              value: auction['auctionId'],
                              isMonospace: true,
                            ),
                            InfoRowWidget(
                              label: 'ราคาที่ชนะ',
                              value:
                                  Format.formatCurrency(auction['finalPrice']),
                              isHighlight: true,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Form fields
                      Text(
                        hasInfo
                            ? 'แก้ไขข้อมูลสำหรับการจัดส่ง:'
                            : 'กรุณากรอกข้อมูลสำหรับการจัดส่ง:',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 16),

                      FormFieldWidget(
                        controller: controllers['firstname']!,
                        label: 'ชื่อ *',
                        icon: Icons.person,
                        hint: 'กรอกชื่อ',
                        requiredField: true,
                      ),
                      const SizedBox(height: 8),

                      FormFieldWidget(
                        controller: controllers['lastname']!,
                        label: 'นามสกุล *',
                        icon: Icons.person,
                        hint: 'กรอกนามสกุล',
                        requiredField: true,
                      ),
                      const SizedBox(height: 8),

                      FormFieldWidget(
                        controller: controllers['phone']!,
                        label: 'เบอร์โทรศัพท์ *',
                        icon: Icons.phone,
                        hint: 'กรอกเบอร์โทรศัพท์',
                        keyboardType: TextInputType.phone,
                        requiredField: true,
                        isPhone: true,
                      ),
                      const SizedBox(height: 8),

                      FormFieldWidget(
                        controller: controllers['email']!,
                        label: 'อีเมล *',
                        icon: Icons.email,
                        hint: 'กรอกอีเมล',
                        keyboardType: TextInputType.emailAddress,
                        requiredField: true,
                        isEmail: true,
                      ),
                      const SizedBox(height: 8),

                      FormFieldWidget(
                        controller: controllers['address']!,
                        label: 'ที่อยู่ *',
                        icon: Icons.location_on,
                        hint: 'กรอกที่อยู่',
                        maxLines: 2,
                        requiredField: true,
                      ),
                      const SizedBox(height: 8),
 Row(
                        children: [
                          Expanded(
                            child: FormFieldWidget(
                              controller: controllers['village']!,
                              label: 'หมู่',
                              icon: Icons.home,
                              hint: 'กรอกหมู่ (ไม่บังคับ)',
                              requiredField: false,
                            ),
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: FormFieldWidget(
                              controller: controllers['road']!,
                              label: 'ถนน',
                              icon: Icons.directions_car,
                              hint: 'กรอกถนน (ไม่บังคับ)',
                              requiredField: false,
                            ),
                          ),
                        ],
                      ),
                      // ซอย (ไม่บังคับ · cm-api เก็บเป็น address.soi · ทางเดิมส่งเป็นช่อง sub เหมือนเดิม)
                      FormFieldWidget(
                        key: const ValueKey('winner_soi_field'),
                        controller: controllers['sub']!,
                        label: 'ซอย',
                        icon: Icons.signpost_outlined,
                        hint: 'เลขหรือชื่อซอย ไม่ต้องพิมพ์คำว่า "ซอย" (ไม่บังคับ)',
                        requiredField: false,
                      ),
                      const SizedBox(height: 8),
                      CascadeAddressDropdowns(
                        controllers: controllers,
                        authService:
                            AuthService(baseUrl: Config.apiUrlotpsever),
                      ),
                      
                      // ข้อมูลที่อยู่เพิ่มเติม
                     
                    
                      const SizedBox(height: 8),
                      FormFieldWidget(
                        controller: controllers['postalCode']!,
                        label: 'รหัสไปรษณีย์',
                        icon: Icons.mail,
                        hint: 'รหัสไปรษณีย์',
                        keyboardType: TextInputType.number,
                        requiredField: false,
                        readOnly: true,
                      ),
                      const SizedBox(height: 8),
                      FormFieldWidget(
                        controller: controllers['country']!,
                        label: 'ประเทศ',
                        icon: Icons.public,
                        hint: 'ประเทศ',
                        requiredField: false,
                      ),

                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: context.bp.primary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(6),
                          border:
                              Border.all(color: context.bp.primary.withOpacity(0.3)),
                        ),
                        child: Text(
                          hasInfo
                              ? '💡 ข้อมูลที่แก้ไขจะถูกบันทึกและใช้สำหรับการประมูลครั้งต่อไป'
                              : '💡 ข้อมูลนี้จะถูกบันทึกและใช้สำหรับการประมูลครั้งต่อไป',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.bp.primary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('ยกเลิก'),
                ),
                ElevatedButton.icon(
                  onPressed: () async {
                    if (formKey.currentState?.validate() ?? false) {
                      try {
                        await saveWinnerInfoToServer();
                        if (!context.mounted) return;
                        Navigator.of(context).pop();
                        // แสดง payment dialog หลังจากบันทึกข้อมูลสำเร็จ
                        showPaymentDialog(context, auction);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                                '${hasInfo ? 'แก้ไข' : 'บันทึก'}ข้อมูลเรียบร้อยแล้ว (${auction['auctionId']})'),
                            backgroundColor: Colors.green,
                            duration: const Duration(seconds: 3),
                          ),
                        );
                      } catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('เกิดข้อผิดพลาด: ${AppError.from(e).message}'),
                            backgroundColor: Colors.red,
                            duration: const Duration(seconds: 3),
                          ),
                        );
                      }
                    }
                  },
                  icon: Icon(hasInfo ? Icons.edit : Icons.save, size: 16),
                  label: Text(hasInfo ? 'แก้ไขข้อมูล' : 'บันทึกข้อมูล'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  static Future<void> _loadWinnerInfo(
      Map<String, TextEditingController> controllers) async {
    final prefs = await SharedPreferences.getInstance();
    controllers['firstname']!.text = prefs.getString('winner_firstname') ?? '';
    controllers['lastname']!.text = prefs.getString('winner_lastname') ?? '';
    controllers['phone']!.text = prefs.getString('winner_phone') ?? '';
    controllers['address']!.text = prefs.getString('winner_address') ?? '';
    controllers['taxNumber']!.text = prefs.getString('winner_tax_number') ?? '';
    controllers['email']!.text = prefs.getString('winner_email') ?? '';
    controllers['provinceId']!.text =
        prefs.getString('winner_province_id') ?? '';
    controllers['districtId']!.text =
        prefs.getString('winner_district_id') ?? '';
    controllers['subDistrictId']!.text =
        prefs.getString('winner_sub_district_id') ?? '';
    controllers['sub']!.text = prefs.getString('winner_sub') ?? '';
    controllers['zipCode']!.text = prefs.getString('winner_zip_code') ?? '';
    // โหลดข้อมูลที่อยู่ใหม่
    controllers['village']!.text = prefs.getString('winner_village') ?? '';
    controllers['road']!.text = prefs.getString('winner_road') ?? '';
    controllers['postalCode']!.text = prefs.getString('winner_postal_code') ?? prefs.getString('winner_zip_code') ?? '';
    controllers['country']!.text = prefs.getString('winner_country') ?? 'Thailand';
  }

  static Future<bool> _hasWinnerInfo(
      Map<String, TextEditingController> controllers) async {
    final prefs = await SharedPreferences.getInstance();
    final firstname = prefs.getString('winner_firstname') ?? '';
    final lastname = prefs.getString('winner_lastname') ?? '';
    final phone = prefs.getString('winner_phone') ?? '';
    final address = prefs.getString('winner_address') ?? '';
    final taxNumber = prefs.getString('winner_tax_number') ?? '';

    // ตรวจสอบข้อมูลที่จำเป็น
    final hasRequiredInfo = firstname.isNotEmpty &&
        lastname.isNotEmpty &&
        phone.isNotEmpty &&
        address.isNotEmpty &&
        taxNumber.isNotEmpty;

    return hasRequiredInfo;
  }
}
