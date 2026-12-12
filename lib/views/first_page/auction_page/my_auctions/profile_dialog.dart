// หน้าประมูลของฉัน: ดึงโปรไฟล์ เติมฟอร์ม และ dialog สรุปข้อมูลก่อนยืนยันผู้ชนะ · แยกจากหน้าหลักใน L2
part of '../my_auctions_page.dart';

extension _ProfileDialog on _MyAuctionsPageState {
  Future<void> _loadProfileAndShowDialog(Map<String, dynamic> auction) async {
    try {
      // ดึง customer ID จาก SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final customerId = prefs.getString('id') ?? '';

      if (customerId.isEmpty) {
        _showValidationError('ไม่พบข้อมูล ID ผู้ใช้ กรุณาเข้าสู่ระบบใหม่');
        return;
      }

      // แสดง loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return AlertDialog(
            content: Row(
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 16),
                Text('กำลังดึงข้อมูลโปรไฟล์...'),
              ],
            ),
          );
        },
      );

      // ดึงข้อมูลโปรไฟล์จาก API
      // ทาง cm-api ใช้ GET /biddee/me (ของตัวเองจาก token) · ทางเดิมใช้ get_customer_data.php
      final profile = CmApi.enabled
          ? await const CmAuthService().profileForForm()
          : await _authService.getProfile(customerId);
      if (!mounted) return;

      // ปิด loading dialog
      Navigator.of(context).pop();

      if (profile != null) {
        // ตรวจสอบข้อมูลที่ขาดหายไป
        final missingFields = _checkMissingFields(profile);

        if (missingFields.isEmpty) {
          // ข้อมูลครบแล้ว แสดงข้อมูลสรุป
          _showProfileSummaryDialog(auction, profile);
        } else {
          // มีข้อมูลขาดหายไป แสดงฟอร์มให้กรอกข้อมูลที่ขาด
          await _showMissingFieldsDialog(auction, profile, missingFields);
        }
      } else {
        _showValidationError('ไม่สามารถดึงข้อมูลโปรไฟล์ได้');
      }
    } catch (e) {
      if (!mounted) return;
      // ปิด loading dialog ถ้ายังเปิดอยู่
      if (Navigator.canPop(context)) {
        Navigator.of(context).pop();
      }
      _showValidationError('เกิดข้อผิดพลาด: ${AppError.from(e).message}');
    }
  }

  // ตรวจสอบข้อมูลที่ขาดหายไป
  List<String> _checkMissingFields(Map<String, dynamic> profile) {
    final missingFields = <String>[];

    // ตรวจสอบข้อมูลที่จำเป็น
    if (profile['fullname']?.isEmpty == true || profile['fullname'] == null) {
      missingFields.add('fullname');
    }
    if (profile['phone']?.isEmpty == true || profile['phone'] == null) {
      missingFields.add('phone');
    }
    if (profile['address']?.isEmpty == true || profile['address'] == null) {
      missingFields.add('address');
    }
    if (profile['province_id']?.isEmpty == true ||
        profile['province_id'] == null) {
      missingFields.add('province_id');
    }
    if (profile['district_id']?.isEmpty == true ||
        profile['district_id'] == null) {
      missingFields.add('district_id');
    }
    if (profile['sub_district_id']?.isEmpty == true ||
        profile['sub_district_id'] == null) {
      missingFields.add('sub_district_id');
    }

    // ตรวจสอบข้อมูลที่อยู่ใหม่ (ไม่บังคับ แต่แนะนำให้กรอก)
    // if (profile['village']?.isEmpty == true || profile['village'] == null) {
    //   missingFields.add('village');
    // }
    // if (profile['road']?.isEmpty == true || profile['road'] == null) {
    //   missingFields.add('road');
    // }
    // if (profile['postal_code']?.isEmpty == true || profile['postal_code'] == null) {
    //   missingFields.add('postal_code');
    // }

    return missingFields;
  }

  // เติมข้อมูลจาก profile ลงใน controllers
  Future<void> _fillControllersWithProfile(Map<String, dynamic> profile) async {
    // แยกชื่อและนามสกุลจาก fullname
    final fullname = profile['fullname'] ?? '';
    final nameParts = fullname.split(' ');
    final firstname = nameParts.isNotEmpty ? nameParts.first : '';
    final lastname = nameParts.length > 1 ? nameParts.sublist(1).join(' ') : '';

    // ปรับเบอร์โทรให้ขึ้นต้นด้วย 0 ถ้าข้อมูลมี 9 หลักและไม่ขึ้นต้นด้วย 0
    final rawPhone = profile['phone'] ?? '';
    final phone = (rawPhone.length == 9 && !rawPhone.startsWith('0'))
        ? '0$rawPhone'
        : rawPhone;

    _controllers['firstname']!.text = firstname;
    _controllers['lastname']!.text = lastname;
    _controllers['phone']!.text = phone;
    _controllers['address']!.text = profile['address'] ?? '';
    _controllers['taxNumber']!.text = profile['tax_number'] ?? '';
    _controllers['email']!.text = profile['email'] ?? '';
    _controllers['provinceId']!.text = profile['province_id'] ?? '';
    _controllers['districtId']!.text = profile['district_id'] ?? '';
    _controllers['subDistrictId']!.text = profile['sub_district_id'] ?? '';
    _controllers['sub']!.text = profile['sub'] ?? '';
    // zip code จะถูกเติมอัตโนมัติเมื่อเลือก sub-district

    // เติมข้อมูลที่อยู่ใหม่
    _controllers['village']!.text = profile['village'] ?? '';
    _controllers['road']!.text = profile['road'] ?? '';
    _controllers['postalCode']!.text =
        profile['postal_code'] ?? profile['zip_code'] ?? '';
    _controllers['country']!.text = profile['country'] ?? 'Thailand';

    // บันทึกข้อมูลลง SharedPreferences ด้วย prefix winner_ เพื่อให้ validateWinnerInfo ใช้งานได้
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('winner_firstname', firstname);
      await prefs.setString('winner_lastname', lastname);
      await prefs.setString('winner_phone', phone);
      await prefs.setString('winner_address', profile['address'] ?? '');
      await prefs.setString('winner_tax_number', profile['tax_number'] ?? '');
      await prefs.setString('winner_email', profile['email'] ?? '');
      await prefs.setString('winner_province_id', profile['province_id'] ?? '');
      await prefs.setString('winner_district_id', profile['district_id'] ?? '');
      await prefs.setString(
          'winner_sub_district_id', profile['sub_district_id'] ?? '');
      await prefs.setString('winner_sub', profile['sub'] ?? '');
      await prefs.setString('winner_zip_code', profile['zip_code'] ?? '');
      // บันทึกข้อมูลที่อยู่ใหม่
      await prefs.setString('winner_village', profile['village'] ?? '');
      await prefs.setString('winner_road', profile['road'] ?? '');
      await prefs.setString('winner_postal_code',
          profile['postal_code'] ?? profile['zip_code'] ?? '');
      await prefs.setString('winner_country', profile['country'] ?? 'Thailand');
    } catch (e) {}
  }

  // แปลงชื่อ field เป็นชื่อที่แสดง
  String _getFieldDisplayName(String field) {
    switch (field) {
      case 'fullname':
        return 'ชื่อ-นามสกุล';
      case 'phone':
        return 'เบอร์โทรศัพท์';
      case 'address':
        return 'ที่อยู่';
      case 'tax_number':
        return 'เลขบัตรประชาชน';
      case 'province_id':
        return 'จังหวัด';
      case 'district_id':
        return 'อำเภอ/เขต';
      case 'sub_district_id':
        return 'ตำบล/แขวง';
      case 'village':
        return 'หมู่';
      case 'road':
        return 'ถนน';
      case 'postal_code':
        return 'รหัสไปรษณีย์';
      case 'country':
        return 'ประเทศ';
      default:
        return field;
    }
  }

  // เพิ่มฟังก์ชันค้นหา zip code จาก addressData
  String? findZipCode(String? provinceId, String? districtId,
      String? subDistrictId, List<Map<String, dynamic>> addressData) {
    final province = addressData.firstWhere(
      (p) => p['id'].toString() == provinceId,
      orElse: () => {},
    );
    if (province.isEmpty) return null;
    final district = (province['districts'] as List).firstWhere(
      (d) => d['id'].toString() == districtId,
      orElse: () => {},
    );
    if (district.isEmpty) return null;
    final subDistrict = (district['sub_districts'] as List).firstWhere(
      (s) => s['id'].toString() == subDistrictId,
      orElse: () => {},
    );
    if (subDistrict.isEmpty) return null;
    return subDistrict['zip_code']?.toString();
  }

  // แสดง dialog สรุปข้อมูลโปรไฟล์
  void _showProfileSummaryDialog(
      Map<String, dynamic> auction, Map<String, dynamic> profile) async {
    // เติมข้อมูลหมู่ ถนน รหัสไปรษณีย์ ประเทศ จาก SharedPreferences ถ้ายังไม่มีใน profile
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    profile['village'] =
        profile['village'] ?? prefs.getString('winner_village') ?? '';
    profile['road'] = profile['road'] ?? prefs.getString('winner_road') ?? '';
    profile['postal_code'] =
        profile['postal_code'] ?? prefs.getString('winner_postal_code') ?? '';
    profile['country'] =
        profile['country'] ?? prefs.getString('winner_country') ?? 'Thailand';

    final zip = findZipCode(
          profile['province_id'],
          profile['district_id'],
          profile['sub_district_id'],
          addressData,
        ) ??
        '';
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.emoji_events, color: Colors.green, size: 24),
              const SizedBox(width: 8),
              const Text('ข้อมูลผู้ชนะการประมูล'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Winner notification
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.green.withOpacity(0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.celebration, color: Colors.green, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'ยินดีด้วย! คุณชนะการประมูล ${auction['title']}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.green,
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
                      dialogs.InfoRowWidget(
                        label: 'เลขที่ประมูล',
                        value: auction['auctionId'],
                        isMonospace: true,
                      ),
                      dialogs.InfoRowWidget(
                        label: 'ราคาที่ชนะ',
                        value: Format.formatCurrency(auction['finalPrice']),
                        isHighlight: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // Profile info summary (ปรับตามที่ต้องการ)
                Text(
                  'ข้อมูลสำหรับการจัดส่ง:',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.bp.primary.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: context.bp.primary.withOpacity(0.2)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      dialogs.InfoRowWidget(
                        label: 'ชื่อ-สกุล',
                        value: profile['fullname'] ?? '',
                      ),
                      dialogs.InfoRowWidget(
                        label: 'เบอร์โทร',
                        value: _formatPhoneWithZero(profile['phone']),
                      ),
                      if (profile['email']?.isNotEmpty == true)
                        dialogs.InfoRowWidget(
                          label: 'อีเมลล์',
                          value: profile['email'] ?? '',
                        ),
                      dialogs.InfoRowWidget(
                        label: 'ที่อยู่เต็ม',
                        value: _formatFullAddressWithZip(profile, zip),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.green.withOpacity(0.3)),
                  ),
                  child: const Text(
                    '✅ ข้อมูลครบถ้วนแล้ว พร้อมสำหรับการจัดส่ง',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.green,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.of(context).pop();
                      // โหลดข้อมูลล่าสุดจาก SharedPreferences ก่อนแสดงฟอร์ม
                      dialogs.AuctionDialogs.showWinnerInfoDialog(
                        context,
                        auction,
                        _controllers,
                        ([Map<String, dynamic>? _]) =>
                            _saveWinnerInfoToServer(auction),
                        _validateForm,
                        _showValidationError,
                      );
                    },
                    icon: Icon(Icons.edit, color: context.bp.primary),
                    label: Text('แก้ไขข้อมูล',
                        style: TextStyle(color: context.bp.primary)),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: context.bp.primary),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      padding: EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      dialogs.AuctionDialogs.showPaymentDialog(
                          context, auction);
                    },
                    icon: Icon(Icons.payment, color: Colors.white),
                    label: Text('ติดต่อชำระเงิน',
                        style: TextStyle(color: Colors.white)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      padding: EdgeInsets.symmetric(vertical: 14),
                      elevation: 2,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('ปิด'),
            ),
          ],
        );
      },
    );
  }

  String _formatPhoneWithZero(String? phone) {
    if (phone == null || phone.isEmpty) return '';
    return phone.startsWith('0') ? phone : '0$phone';
  }

  String _formatFullAddressWithZip(Map<String, dynamic> profile, String zip) {
    final address = profile['address'] ?? '';
    final village = profile['village'] ?? '';
    final road = profile['road'] ?? '';
    final sub = profile['sub'] ?? '';
    final subDistrict = profile['sub_district_name'] ?? '';
    final district = profile['district_name'] ?? '';
    final province = profile['province_name'] ?? '';
    final country = profile['country'] ?? 'Thailand';

    // สร้างที่อยู่เต็มรูปแบบ พร้อมตัวย่อ
    final List<String> addressParts = [];
    if (address.isNotEmpty) addressParts.add(address);
    if (village.isNotEmpty) addressParts.add('หมู่ $village');
    if (road.isNotEmpty) addressParts.add('ถ.$road');
    if (sub.isNotEmpty) addressParts.add('ซอย $sub');
    if (subDistrict.isNotEmpty) addressParts.add('ต.$subDistrict');
    if (district.isNotEmpty) addressParts.add('อ.$district');
    if (province.isNotEmpty) addressParts.add('จ.$province');
    if (zip.isNotEmpty) addressParts.add(zip);
    if (country.isNotEmpty) addressParts.add(country);
    return addressParts.join(' ');
  }

  Future<void> _showMissingFieldsDialog(Map<String, dynamic> auction,
      Map<String, dynamic> profile, List<String> missingFields) async {
    // เติมข้อมูลที่มีอยู่แล้วใน controllers
    await _fillControllersWithProfile(profile);
    if (!mounted) return;

    // แสดง dialog แจ้งเตือนข้อมูลที่ขาด
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.warning, color: Colors.orange, size: 24),
              const SizedBox(width: 8),
              const Text('ข้อมูลไม่ครบถ้วน'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'กรุณากรอกข้อมูลที่ขาดหายไปเพื่อดำเนินการต่อ:',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              SizedBox(height: 12),
              ...missingFields
                  .map((field) => Padding(
                        padding: EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Icon(Icons.error, color: Colors.red, size: 16),
                            SizedBox(width: 8),
                            Text(_getFieldDisplayName(field)),
                          ],
                        ),
                      ))
                  .toList(),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('ยกเลิก'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(context).pop();
                // โหลดข้อมูลล่าสุดจาก SharedPreferences ก่อนแสดงฟอร์ม
                dialogs.AuctionDialogs.showWinnerInfoDialog(
                  context,
                  auction,
                  _controllers,
                  ([Map<String, dynamic>? _]) =>
                      _saveWinnerInfoToServer(auction),
                  _validateForm,
                  _showValidationError,
                );
              },
              child: const Text('กรอกข้อมูล'),
            ),
          ],
        );
      },
    );
  }
}
