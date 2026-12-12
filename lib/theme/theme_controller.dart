import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../services/app_theme_service.dart';
import 'bid_palette.dart';

/// เลือกธีมที่แอปใช้ (provider ตัวเดิม ไม่ใช้ state management ใหม่)
///
/// ลำดับ: ธีมที่ผู้ใช้เลือกเอง → ค่าเริ่มต้นจากแอดมิน (cm-api · ค่าล่าสุดเก็บในเครื่อง) → แบบปัจจุบัน
class ThemeController extends ChangeNotifier {
  ThemeController();

  /// ตัวที่แอปใช้ทั้งแอป
  static final ThemeController instance = ThemeController();

  /// ตัวที่อยู่เหนือ [context] (provider ใน MyApp) · ไม่มี provider (เช่น test หน้าเดี่ยว) ใช้ [instance]
  /// ไม่ผูกการ rebuild · หน้าที่ต้องเปลี่ยนตามให้ครอบด้วย ListenableBuilder
  static ThemeController of(BuildContext context) {
    try {
      return Provider.of<ThemeController>(context, listen: false);
    } on ProviderNotFoundException {
      return instance;
    }
  }

  AppThemeId? _userChoice;
  AppThemeId? _serverDefault;

  /// ธีมที่ผู้ใช้เลือกเอง (null = ตามค่าเริ่มต้นของระบบ)
  AppThemeId? get userChoice => _userChoice;

  /// ค่าเริ่มต้นของระบบ (แอดมินตั้ง) · ไม่รู้ = แบบปัจจุบัน
  AppThemeId get systemDefault => _serverDefault ?? AppThemeId.current;

  /// ธีมที่ใช้จริงตอนนี้
  AppThemeId get effective => _userChoice ?? systemDefault;

  /// อ่านค่าในเครื่อง (เรียกก่อน runApp ให้หน้าแรกเป็นธีมที่ถูกเลย)
  Future<void> load() async {
    _userChoice = await AppThemeService.readUserChoice();
    _serverDefault = await AppThemeService.readCachedDefault();
    notifyListeners();
  }

  /// ถามค่าเริ่มต้นใหม่จากเซิร์ฟเวอร์ (ถามไม่ได้ = ใช้ค่าเดิม)
  Future<void> refresh() async {
    final fresh = await AppThemeService.fetchDefault();
    if (fresh != null && fresh != _serverDefault) {
      _serverDefault = fresh;
      notifyListeners();
    }
  }

  /// ผู้ใช้เลือกธีม (null = กลับไปใช้ค่าเริ่มต้นของระบบ) มีผลทันที
  Future<void> choose(AppThemeId? id) async {
    _userChoice = id;
    notifyListeners();
    await AppThemeService.saveUserChoice(id);
  }

  /// แอดมินเพิ่งเปลี่ยนค่าเริ่มต้น
  void setSystemDefault(AppThemeId id) {
    if (_serverDefault == id) return;
    _serverDefault = id;
    notifyListeners();
  }

  /// ล้างค่า (ใช้ใน test)
  @visibleForTesting
  void reset() {
    _userChoice = null;
    _serverDefault = null;
    notifyListeners();
  }
}

/// สีของธีมที่ใช้อยู่ สำหรับโค้ดที่ไม่มี BuildContext (เช่น ตัวสร้างส่วนฟอร์มแบบ static)
/// หน้าที่มี context ให้ใช้ `context.bp` ซึ่งเปลี่ยนตามทันทีเมื่อสลับธีม
BidPalette get activePalette => BidPalette.of(ThemeController.instance.effective);
