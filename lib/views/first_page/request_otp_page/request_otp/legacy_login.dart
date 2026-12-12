// login ทางเดิม (HR-API-morket): เช็คเบอร์ ลงทะเบียนสมาชิกใหม่ ยืนยัน OTP · ลบได้เมื่อ cm-api ขึ้นจริง · แยกจากหน้าหลักใน L2
part of '../request_otp_login.dart';

extension _LegacyLogin on _RequestOtpLoginPageState {
  void _submitPhoneNumber() async {
    final phoneNumber = _phoneController.text;
    if (CmApi.enabled) return _submitPhoneCm(phoneNumber);

    // Demo Mode for Apple Review
    if (phoneNumber == '0001112345') {
      // ใช้ UserDataManager สำหรับ Demo Mode
      final demoData = {
        'phone_number': '0001112345',
        'token_otp': 'demo_token',
        'id': 'APPLE_TEST_ID',
        'email': 'demo@example.com',
        'role': 'customer',
        'is_admin': false,
        'name': 'Demo User',
        'profile_picture': null,
        'type': 'individual',
        'address': 'Demo Address',
        'status': 'active',
      };
      
      await UserDataManager.saveUserData(demoData);
      
      AppLog.d('=== Demo Mode Setup ===');
      AppLog.d('User ID: APPLE_TEST_ID');
      AppLog.d('Phone Number: 0001112345');
      AppLog.d('Role: customer');
      AppLog.d('Is Admin: false');

      if (!mounted) return;
      _update(() {
        _refno = 'DEMO';
      });
      _showOtpDialogWithResend();
      return;
    }

    if (phoneNumber.isEmpty || !RegExp(r'^[0-9]{10}$').hasMatch(phoneNumber)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('กรุณากรอกเบอร์โทรศัพท์ที่ถูกต้อง')),
      );
      return;
    }
    _startLoadingDialog(context); // แสดงสถานะโหลด
    try {
      final userData = await _authService.checkPhoneNumber(phoneNumber);
      if (!mounted) return;

      if (userData == null) {
        _stopLoadingDialog(context);
        _showRegistrationDialog(phoneNumber);
        return;
      }

      final status = userData['status'];
      if (status == 'deleted') {
        _stopLoadingDialog(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('เบอร์นี้ถูกลบไปแล้ว กรุณาติดต่อผู้ดูแลระบบ'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      if (status == 'not_found') {
        _stopLoadingDialog(context);
        _showRegistrationDialog(phoneNumber);
        return;
      }

      // ถ้า isdelete == 'f' หรือค่าว่าง/null ให้เข้าใช้งานได้ตามปกติ
      final normalizedPhone =
          _normalizePhoneNumber(userData['phone_number']?.toString());
      final updatedUserData = Map<String, dynamic>.from(userData);
      updatedUserData['phone_number'] =
          normalizedPhone.isNotEmpty ? normalizedPhone : _normalizePhoneNumber(phoneNumber);

      // ถ้า isdelete == 'f' หรือค่าว่าง/null ให้เข้าใช้งานได้ตามปกติ
      // เก็บข้อมูลผู้ใช้ไว้สำหรับใช้ในขั้นตอน OTP verification
      _userDataFromPhoneCheck = updatedUserData;
      
      // ใช้ UserDataManager เพื่อบันทึกข้อมูลผู้ใช้
      await UserDataManager.saveUserData(_userDataFromPhoneCheck!);
      
      // ตรวจสอบข้อมูลที่บันทึกจริงจาก SharedPreferences
      final savedData = await UserDataManager.getUserData();
      if (!mounted) return;
      
      AppLog.d('=== Raw API Data ===');
      AppLog.d('API Role: ${userData['role']}');
      AppLog.d('API Is Admin: ${userData['is_admin']}');
      AppLog.d('API User Type: ${userData['user_type']}');
      
      AppLog.d('=== Saved Data Verification ===');
      AppLog.d('Saved Role: ${savedData['role']}');
      AppLog.d('Saved Is Admin: ${savedData['is_admin']}');
      
      // แสดงข้อมูลที่บันทึก
      final phone_number = _safeGetString(_userDataFromPhoneCheck!, 'phone_number');
      final phone_id = _safeGetString(userData, 'id');
      final userName = _safeGetString(userData, 'name');
      final role = savedData['role'] ?? ''; // ใช้ข้อมูลจาก SharedPreferences
      final isAdmin = savedData['is_admin'] ?? false; // ใช้ข้อมูลจาก SharedPreferences

      AppLog.d('=== User Login Data ===');
      AppLog.d('User ID: $phone_id');
      AppLog.d('Phone Number: $phone_number');
      AppLog.d('User Name: $userName');
      AppLog.d('Role: $role');
      AppLog.d('Is Admin: $isAdmin');
      AppLog.d('Status: $status');
      
      // ตรวจสอบ role และแสดงข้อความ
      if (isAdmin) {
        AppLog.d('🔴 ADMIN LOGIN DETECTED - จะไปหน้า Admin Dashboard');
      } else {
        AppLog.d('🔵 CUSTOMER LOGIN DETECTED - จะไปหน้า Customer Chat');
      }
      // ส่ง OTP ทันทีเพื่อเข้าสู่ระบบ
      final otpResponse = await _authService.sendOtp(phoneNumber);
      if (!mounted) return;
      _stopLoadingDialog(context); // ปิดสถานะโหลด
      if (otpResponse != null) {
        _update(() {
          _refno = otpResponse['refno'];
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('OTP ถูกส่งไปยังเบอร์โทรของคุณแล้ว'),
            backgroundColor: Colors.green,
          ),
        );
        _startCountdown();
        // แสดง OTP Dialog อัตโนมัติ (แบบใหม่)
        _showOtpDialogWithResend();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('ไม่สามารถส่ง OTP ได้ กรุณาลองอีกครั้ง'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      _stopLoadingDialog(context); // ปิดสถานะโหลด
      AppLog.w('Error: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('เกิดข้อผิดพลาด: ${AppError.from(e).message}')),
      );
    }
  }

  // เพิ่มเมธอดใหม่สำหรับแสดง popup ลงทะเบียน
  void _showRegistrationDialog(String phoneNumber) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Column(
          children: [
            Icon(Icons.person_add, color: context.bp.primary, size: 48),
            SizedBox(height: 12),
            Text(
              'ไม่พบเบอร์โทรในระบบ',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
                color: context.bp.primary,
              ),
            ),
          ],
        ),
        content: Text(
          'เบอร์โทรนี้ยังไม่ได้ลงทะเบียนในระบบ\nต้องการลงทะเบียนใหม่หรือไม่?',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            icon: Icon(Icons.close, color: Colors.white),
            label: Text('ยกเลิก', style: TextStyle(color: Colors.white)),
            onPressed: () => Navigator.pop(context),
          ),
          SizedBox(width: 10),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.bp.primary,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            icon: Icon(Icons.check, color: Colors.white),
            label: Text('ตกลง', style: TextStyle(color: Colors.white)),
            onPressed: () {
              Navigator.pop(context);
              _startRegistrationProcess(phoneNumber);
            },
          ),
        ],
      ),
    );
  }

  // เพิ่มเมธอดใหม่สำหรับเริ่มกระบวนการลงทะเบียน
  void _startRegistrationProcess(String phoneNumber) async {
    _startLoadingDialog(context);

    try {
      // ส่ง OTP สำหรับลงทะเบียน
      final otpResponse = await _authService.sendOtp(phoneNumber);
      if (!mounted) return;
      _stopLoadingDialog(context);

      if (otpResponse != null) {
        _update(() {
          _refno = otpResponse['refno'];
        });

        // เริ่ม countdown timer
        _startCountdown();

        // แสดง dialog สำหรับกรอก OTP
        _showRegistrationOtpDialog(phoneNumber);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ไม่สามารถส่ง OTP ได้ กรุณาลองอีกครั้ง')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      _stopLoadingDialog(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('เกิดข้อผิดพลาด: ${AppError.from(e).message}')),
      );
    }
  }

  // เพิ่มเมธอดใหม่สำหรับแสดง dialog กรอก OTP ลงทะเบียน
  void _showRegistrationOtpDialog(String phoneNumber) {
    final TextEditingController otpController = TextEditingController();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Column(
            children: [
              Icon(Icons.verified_user, color: context.bp.primary, size: 48),
              SizedBox(height: 12),
              Text(
                'ยืนยันการลงทะเบียน',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                  color: context.bp.primary,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'เราได้ส่ง OTP ไปยังหมายเลขโทรศัพท์ของคุณ\nกรุณายืนยันรหัส OTP เพื่อลงทะเบียน',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16),
              ),
              SizedBox(height: 20),
              Text(
                'REFNO: $_refno',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: context.bp.primary,
                ),
              ),
              SizedBox(height: 20),
              TextField(
                controller: otpController,
                decoration: InputDecoration(
                  labelText: 'กรอกรหัส OTP',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                keyboardType: TextInputType.number,
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () => Navigator.pop(context),
              child: Text('ยกเลิก', style: TextStyle(color: Colors.white)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: context.bp.primary,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () async {
                final pin = otpController.text;

                if (pin.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('กรุณากรอกรหัส OTP')),
                  );
                  return;
                }

                _startLoadingDialog(context);
                final response = await _authService.verifyOtp(phoneNumber, pin);
                if (!context.mounted) return;
                _stopLoadingDialog(context);

                if (response['success']) {
                  // เก็บ navigator/messenger ไว้ก่อน เพราะ dialog จะถูกปิด
                  final navigator = Navigator.of(context);
                  final messenger = ScaffoldMessenger.of(context);
                  Navigator.pop(context); // ปิด OTP dialog

                  // บันทึกข้อมูลการลงทะเบียน
                  await UserDataManager.saveUserData(response);
                  
                  // แสดงข้อมูลที่บันทึก
                  final role = response['role'] ?? '';
                  final isAdmin = response['is_admin'] ?? false;
                  
                  AppLog.d('=== Registration Success ===');
                  AppLog.d('User ID: ${response['id']}');
                  AppLog.d('Phone Number: $phoneNumber');
                  AppLog.d('Role: $role');
                  AppLog.d('Is Admin: $isAdmin');

                  // แสดงข้อความสำเร็จ
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('ลงทะเบียนสำเร็จ! ยินดีต้อนรับสู่ระบบ'),
                      backgroundColor: Colors.green,
                    ),
                  );

                  // ไปยังหน้า HomeScreen
                  navigator.pushReplacement(
                    MaterialPageRoute(
                      builder: (context) => HomeScreen(),
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('ยืนยัน OTP ไม่สำเร็จ กรุณาลองอีกครั้ง'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              child: Text('ยืนยัน', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  void _startCountdown([int seconds = 60]) {
    _timer?.cancel();
    _update(() {
      _isRequestEnabled = false;
      _countdown = seconds;
    });

    _timer = Timer.periodic(Duration(seconds: 1), (timer) {
      if (_countdown > 0) {
        _update(() {
          _countdown--;
        });
      } else {
        timer.cancel();
        _update(() {
          _isRequestEnabled = true;
        });
      }
    });
  }

  void _verifyOTP() async {
    final pin = _pinController.text;
    final phoneNumber = _phoneController.text;
    if (CmApi.enabled) return _verifyCm(phoneNumber, pin);

    // Demo Mode
    if (phoneNumber == '0001112345' && pin == '12345') {
      // ใช้ UserDataManager สำหรับ Demo Mode
      final demoData = {
        'phone_number': '0001112345',
        'token_otp': 'demo_token',
        'id': '999',
        'email': 'nick888@hmail.com',
        'role': 'customer',
        'is_admin': false,
        'name': 'Demo User',
        'profile_picture': null,
        'type': 'individual',
        'address': 'Demo Address',
        'status': 'active',
      };
      
      await UserDataManager.saveUserData(demoData);
      
      AppLog.d('=== Demo Mode Login ===');
      AppLog.d('User ID: 999');
      AppLog.d('Phone Number: 0001112345');
      AppLog.d('Role: customer');
      AppLog.d('Is Admin: false');
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('เข้าสู่ Demo Mode')),
      );

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => HomeScreen(),
        ),
      );
      return;
    }

    if (pin.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('กรุณากรอกรหัส PIN')),
      );
      return;
    }

    _startLoadingDialog(context); // เริ่มแสดงสถานะโหลด
    final response = await _authService.verifyOtp(phoneNumber, pin);
    if (!mounted) return;
    _stopLoadingDialog(context); // หยุดแสดงสถานะโหลด

    if (response['success']) {
      final id = int.tryParse(response['id'].toString()) ?? 0;

      if (id > 0) {
        // ใช้ข้อมูลจากขั้นตอน phone check แทน response ของ OTP
        final userDataToSaveMap =
            Map<String, dynamic>.from(_userDataFromPhoneCheck ?? response);
        final normalizedPhoneNumber = _normalizePhoneNumber(
            userDataToSaveMap['phone_number']?.toString());
        userDataToSaveMap['phone_number'] = normalizedPhoneNumber.isNotEmpty
            ? normalizedPhoneNumber
            : _normalizePhoneNumber(phoneNumber);
        
        AppLog.d('=== OTP Verification ===');
        AppLog.d('Using data from phone check: ${_userDataFromPhoneCheck != null}');
        AppLog.d('OTP Response ID: ${response['id']}');
        AppLog.d('Phone Check ID: ${_userDataFromPhoneCheck?['id']}');
        
        // ใช้ UserDataManager เพื่อบันทึกข้อมูลการล็อกอิน
        await UserDataManager.saveUserData(userDataToSaveMap);
        
        // ตรวจสอบข้อมูลที่บันทึกจริงจาก SharedPreferences
        final savedData = await UserDataManager.getUserData();
        if (!mounted) return;
        
        AppLog.d('=== Raw OTP Response Data ===');
        AppLog.d('Response Role: ${response['role']}');
        AppLog.d('Response Is Admin: ${response['is_admin']}');
        AppLog.d('Response User Type: ${response['user_type']}');
        
        AppLog.d('=== Phone Check Data Used ===');
        AppLog.d('Phone Check Role: ${_userDataFromPhoneCheck?['role']}');
        AppLog.d('Phone Check Is Admin: ${_userDataFromPhoneCheck?['is_admin']}');
        AppLog.d('Phone Check User Type: ${_userDataFromPhoneCheck?['user_type']}');
        
        AppLog.d('=== Saved Data Verification ===');
        AppLog.d('Saved Role: ${savedData['role']}');
        AppLog.d('Saved Is Admin: ${savedData['is_admin']}');
        
        // แสดงข้อมูลที่บันทึก
        final role = savedData['role'] ?? ''; // ใช้ข้อมูลจาก SharedPreferences
        final isAdmin = savedData['is_admin'] ?? false; // ใช้ข้อมูลจาก SharedPreferences
        
        AppLog.d('=== OTP Verification Success ===');
        AppLog.d('User ID: $id');
        AppLog.d('Phone Number: $phoneNumber');
        AppLog.d('Role: $role');
        AppLog.d('Is Admin: $isAdmin');
        
        // ตรวจสอบ role และแสดงข้อความ
        if (isAdmin) {
          AppLog.d('🔴 ADMIN LOGIN DETECTED - จะไปหน้า Admin Dashboard');
        } else {
          AppLog.d('🔵 CUSTOMER LOGIN DETECTED - จะไปหน้า Customer Chat');
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ยืนยันสำเร็จ!')),
        );

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => HomeScreen(),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ยืนยันไม่สำเร็จ กรุณาลองอีกครั้ง')),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ยืนยันไม่สำเร็จ กรุณาลองอีกครั้ง')),
      );
    }
  }
}
