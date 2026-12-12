import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/utils/user_data_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ออกจากระบบแล้วสถานะของบัญชีเดิม (รับข่าวสาร · ยืนยันอีเมล) ต้องไม่ค้างให้ผู้ใช้คนถัดไปในเครื่องเดียวกัน
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('clearUserData ลบสถานะรับข่าวสารและยืนยันอีเมลของบัญชีเดิม แต่จำอีเมลล่าสุดไว้กรอกให้', () async {
    SharedPreferences.setMockInitialValues({
      CmAuthService.marketingOptInKey: true,
      CmAuthService.emailVerifiedKey: true,
      CmAuthService.lastEmailKey: 'a@example.com',
    });

    await UserDataManager.clearUserData();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(CmAuthService.marketingOptInKey), isFalse);
    expect(prefs.containsKey(CmAuthService.emailVerifiedKey), isFalse);
    expect(prefs.getString(CmAuthService.lastEmailKey), 'a@example.com');
  });
}
