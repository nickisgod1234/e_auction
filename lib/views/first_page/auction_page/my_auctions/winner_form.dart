// หน้าประมูลของฉัน: ตรวจและบันทึกข้อมูลผู้ชนะ (ชื่อ ที่อยู่ ข้อมูลซ้ำ) · แยกจากหน้าหลักใน L2
part of '../my_auctions_page.dart';

extension _WinnerForm on _MyAuctionsPageState {
  // แสดง popup dialog สำหรับข้อมูลที่ซ้ำ
  void _showDuplicateFieldDialog(BuildContext rootContext, String fieldName,
      String fieldKey, Map<String, dynamic> auction) {
    final TextEditingController newValueController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      showDialog(
        context: rootContext, // ใช้ context หลัก
        barrierDismissible: false,
        useRootNavigator: true,
        builder: (BuildContext context) {
          return AlertDialog(
            title: Row(
              children: [
                Icon(Icons.warning, color: Colors.orange, size: 24),
                SizedBox(width: 8),
                Text('ข้อมูลซ้ำ'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$fieldName นี้ถูกใช้ไปแล้ว กรุณาใส่ $fieldName ใหม่:',
                  style: TextStyle(fontSize: 16),
                ),
                SizedBox(height: 16),
                TextField(
                  controller: newValueController,
                  decoration: InputDecoration(
                    labelText: fieldName,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    hintText: 'ใส่ $fieldName ใหม่',
                  ),
                  keyboardType: _getKeyboardType(fieldKey),
                ),
                SizedBox(height: 12),
                Text(
                  'หลังจากแก้ไข กรุณากดบันทึกในหน้าหลักอีกครั้ง',
                  style: TextStyle(fontSize: 12, color: context.bp.muted),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text('ยกเลิก'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final newValue = newValueController.text.trim();
                  if (newValue.isNotEmpty) {
                    _controllers[fieldKey]?.text = newValue;
                    Navigator.of(context).pop(); // ปิด popup
                    final success = await _saveWinnerInfoToServer(auction);
                    if (!rootContext.mounted) return;
                    if (success) {
                      Navigator.of(rootContext).pop(); // ปิด dialog หลัก
                      dialogs.AuctionDialogs.showPaymentDialog(
                          rootContext, auction);
                    }
                    // ถ้าไม่ success จะวน popup เดิมอีกครั้ง
                  } else {
                    _showValidationError('กรุณาใส่ $fieldName');
                  }
                },
                child: Text('บันทึก'),
              ),
            ],
          );
        },
      );
    });
  }

  // กำหนด keyboard type ตามประเภทข้อมูล
  TextInputType _getKeyboardType(String fieldKey) {
    switch (fieldKey) {
      case 'email':
        return TextInputType.emailAddress;
      case 'phone':
        return TextInputType.phone;
      case 'taxNumber':
        return TextInputType.number;
      default:
        return TextInputType.text;
    }
  }

  // Check if winner information exists
  Future<bool> _hasWinnerInfo() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final firstname = prefs.getString('winner_firstname') ?? '';
      final lastname = prefs.getString('winner_lastname') ?? '';
      final phone = prefs.getString('winner_phone') ?? '';
      final address = prefs.getString('winner_address') ?? '';
      final provinceId = prefs.getString('winner_province_id') ?? '';
      final districtId = prefs.getString('winner_district_id') ?? '';
      final subDistrictId = prefs.getString('winner_sub_district_id') ?? '';

      // ตรวจสอบข้อมูลที่จำเป็น
      final hasRequiredInfo = firstname.isNotEmpty &&
          lastname.isNotEmpty &&
          phone.isNotEmpty &&
          address.isNotEmpty &&
          provinceId.isNotEmpty &&
          districtId.isNotEmpty &&
          subDistrictId.isNotEmpty;

      return hasRequiredInfo;
    } catch (e) {
      return false;
    }
  }

  // Save winner information using WinnerService
  Future<bool> _saveWinnerInfoToServer([Map<String, dynamic>? auction]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getString('id') ?? '';

      if (userId.isEmpty) {
        throw Exception('ไม่พบข้อมูล ID ผู้ใช้');
      }

      // สร้างข้อมูลผู้ชนะจาก form controllers
      final winnerInfo = WinnerService.createWinnerInfo(
        customerId: userId,
        fullname:
            '${_controllers['firstname']!.text} ${_controllers['lastname']!.text}'
                .trim(),
        email: _controllers['email']!.text,
        phone: _controllers['phone']!.text,
        addr: _controllers['address']!.text,
        provinceId: _controllers['provinceId']!.text,
        districtId: _controllers['districtId']!.text,
        subDistrictId: _controllers['subDistrictId']!.text,
        sub: _controllers['sub']!.text,
        taxNumber: _controllers['taxNumber']!.text,
        // ข้อมูลที่อยู่ใหม่
        village: _controllers['village']!.text,
        road: _controllers['road']!.text,
        postalCode: _controllers['zipCode']!
            .text, // ใช้ zipCode controller สำหรับ postalCode
        country: _controllers['country']!.text.isNotEmpty
            ? _controllers['country']!.text
            : 'Thailand',
      );

      // บันทึกข้อมูลผู้ชนะ
      final result = await WinnerService.saveWinnerInfo(winnerInfo);

      if (result['success'] == true) {
        // บันทึกข้อมูลลง SharedPreferences ด้วย prefix winner_ เพื่อให้ validateWinnerInfo ใช้งานได้
        await prefs.setString(
            'winner_firstname', _controllers['firstname']!.text);
        await prefs.setString(
            'winner_lastname', _controllers['lastname']!.text);
        await prefs.setString('winner_phone', _controllers['phone']!.text);
        await prefs.setString('winner_address', _controllers['address']!.text);
        await prefs.setString(
            'winner_tax_number', _controllers['taxNumber']!.text);
        await prefs.setString('winner_email', _controllers['email']!.text);
        await prefs.setString(
            'winner_province_id', _controllers['provinceId']!.text);
        await prefs.setString(
            'winner_district_id', _controllers['districtId']!.text);
        await prefs.setString(
            'winner_sub_district_id', _controllers['subDistrictId']!.text);
        await prefs.setString('winner_sub', _controllers['sub']!.text);
        await prefs.setString('winner_zip_code', _controllers['zipCode']!.text);
        // บันทึกข้อมูลที่อยู่ใหม่
        await prefs.setString('winner_village', _controllers['village']!.text);
        await prefs.setString('winner_road', _controllers['road']!.text);
        await prefs.setString(
            'winner_postal_code', _controllers['zipCode']!.text);
        await prefs.setString(
            'winner_country',
            _controllers['country']!.text.isNotEmpty
                ? _controllers['country']!.text
                : 'Thailand');
        return true; // บันทึกสำเร็จ
      } else {
        if (!mounted) return false;
        // ตรวจสอบข้อความ error จาก API และแสดง popup dialog แจ้งเตือน
        final message = result['message']?.toString() ?? '';

        if (message.toLowerCase().contains('email already exists') ||
            (message.toLowerCase().contains('อีเมล') &&
                message.toLowerCase().contains('ซ้ำ'))) {
          if (auction != null) {
            _showDuplicateFieldDialog(context, 'อีเมล', 'email', auction);
          } else {
            _showValidationError('อีเมลนี้ถูกใช้ไปแล้ว กรุณาใช้อีเมลอื่น');
          }
          return false;
        } else if (message.toLowerCase().contains('phone already exists') ||
            (message.toLowerCase().contains('เบอร์โทร') &&
                message.toLowerCase().contains('ซ้ำ'))) {
          if (auction != null) {
            _showDuplicateFieldDialog(
                context, 'เบอร์โทรศัพท์', 'phone', auction);
          } else {
            _showValidationError(
                'เบอร์โทรศัพท์นี้ถูกใช้ไปแล้ว กรุณาใช้เบอร์อื่น');
          }
          return false;
        } else if (message
                .toLowerCase()
                .contains('tax number already exists') ||
            (message.toLowerCase().contains('เลขบัตรประชาชน') &&
                message.toLowerCase().contains('ซ้ำ'))) {
          if (auction != null) {
            _showDuplicateFieldDialog(
                context, 'เลขบัตรประชาชน', 'taxNumber', auction);
          } else {
            _showValidationError(
                'เลขบัตรประชาชนนี้ถูกใช้ไปแล้ว กรุณาใช้เลขบัตรอื่น');
          }
          return false;
        } else {
          _showValidationError('บันทึกข้อมูลไม่สำเร็จ: $message');
          return false;
        }
      }
    } catch (e) {
      // แสดง error ที่เกิดจาก network หรือ error อื่นๆ
      _showValidationError('เกิดข้อผิดพลาดในการเชื่อมต่อ: ${AppError.from(e).message}');
      return false; // บันทึกไม่สำเร็จ
    }
  }

  bool _validateForm() {
    // Since we only need user_id, always return true
    return true;
  }
}
