import 'package:e_auction/core/token_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ที่เก็บที่อ่านพลาดตามจำนวนครั้งที่กำหนด แล้วค่อยอ่านได้ (จำลอง Keystore ยังไม่พร้อมตอนเปิดเครื่อง)
class _FlakyStorage extends Fake implements FlutterSecureStorage {
  _FlakyStorage(this.failures, [this.value]);

  int failures;
  String? value;
  int reads = 0;
  int deletes = 0;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    reads++;
    if (failures > 0) {
      failures--;
      throw Exception('keystore ยังไม่พร้อม');
    }
    return value;
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    deletes++;
    value = null;
  }
}

// iOS ไม่ลบ Keychain ตอนถอนแอป: token ที่ค้างจากการติดตั้งก่อนต้องไม่ทำให้ login ค้าง
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ลงแอปใหม่ (ไม่มีธงใน prefs) แต่มี token ค้างใน Keychain → ถือว่ายังไม่ login และล้าง token ทิ้ง', () async {
    FlutterSecureStorage.setMockInitialValues({'cm_api_token': 'token-เก่า'});
    SharedPreferences.setMockInitialValues({});
    final store = SecureTokenStore();
    expect(await store.read(), isNull);
    expect(await const FlutterSecureStorage().read(key: 'cm_api_token'), isNull);
  });

  test('login ในการติดตั้งนี้ → อ่าน token ได้ตามปกติ', () async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final store = SecureTokenStore();
    await store.write('token-ใหม่');
    expect(await store.read(), 'token-ใหม่');
  });

  test('logout แล้ว → อ่านได้ null', () async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final store = SecureTokenStore();
    await store.write('t');
    await store.clear();
    expect(await store.read(), isNull);
  });

  group('อ่านพลาดชั่วคราว ต้องไม่ถือว่ายังไม่ login (กันขอ OTP โดยไม่จำเป็น)', () {
    test('พลาด 2 ครั้งแล้วอ่านได้ → ได้ token เดิม ไม่ลบทิ้ง', () async {
      SharedPreferences.setMockInitialValues({SecureTokenStore.installFlagKey: true});
      final storage = _FlakyStorage(2, 'token-เดิม');
      final store = SecureTokenStore(storage, const [Duration.zero, Duration.zero]);
      expect(await store.readStrict(), 'token-เดิม');
      expect(await store.read(), 'token-เดิม');
      expect(storage.deletes, 0);
    });

    test('พลาดทุกรอบ → readStrict แจ้งว่าอ่านไม่ได้ (ไม่ใช่ไม่มี token) · read คืน null ให้คำขอได้ 401 แทน', () async {
      SharedPreferences.setMockInitialValues({SecureTokenStore.installFlagKey: true});
      final storage = _FlakyStorage(99, 'token-เดิม');
      final store = SecureTokenStore(storage, const [Duration.zero, Duration.zero]);
      await expectLater(store.readStrict(), throwsA(isA<TokenReadException>()));
      expect(storage.reads, 3, reason: 'ลองทั้งหมด 3 รอบ');
      expect(await store.read(), isNull);
      expect(storage.deletes, 0, reason: 'อ่านพลาดต้องไม่ลบ token');
    });

    test('ไม่มี token จริง → null โดยไม่โยน error', () async {
      SharedPreferences.setMockInitialValues({SecureTokenStore.installFlagKey: true});
      final store = SecureTokenStore(_FlakyStorage(0), const [Duration.zero]);
      expect(await store.readStrict(), isNull);
    });
  });

  test('write รอให้ธงการติดตั้งบันทึกเสร็จก่อนคืนค่า (ปิดแอปทันทีหลัง login แล้วยังอยู่)', () async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    await SecureTokenStore().write('t');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(SecureTokenStore.installFlagKey), isTrue);
  });

  test('MemoryTokenStore จำลองอ่านพลาดได้', () async {
    final store = MemoryTokenStore('t')..failNextReads = 1;
    await expectLater(store.readStrict(), throwsA(isA<TokenReadException>()));
    expect(await store.readStrict(), 't');
  });
}
