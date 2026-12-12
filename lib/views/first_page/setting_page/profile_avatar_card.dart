import 'package:flutter/material.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/profile_service.dart';

/// การ์ดรูปโปรไฟล์บนหน้าตั้งค่า (ทาง cm-api) · แตะรูปหรือปุ่ม เปลี่ยนรูป → ถ่ายรูป / เลือกจากคลัง / ลบรูป
///
/// เซิร์ฟเวอร์ตัดจัตุรัส ย่อ 512 px และตัด EXIF ให้แล้ว แอปย่อก่อนส่ง (1024 px) แค่ให้อัปโหลดเร็ว
class ProfileAvatarCard extends StatefulWidget {
  const ProfileAvatarCard({super.key});

  /// ตัวเลือกรูป (test เปลี่ยนได้) → path ไฟล์ในเครื่อง หรือ null ถ้าผู้ใช้ยกเลิก
  static Future<String?> Function(ImageSource source) pickImage = _pick;

  static Future<String?> _pick(ImageSource source) async {
    final file = await ImagePicker()
        .pickImage(source: source, maxWidth: 1024, maxHeight: 1024, imageQuality: 85);
    return file?.path;
  }

  @override
  State<ProfileAvatarCard> createState() => _ProfileAvatarCardState();
}

class _ProfileAvatarCardState extends State<ProfileAvatarCard> {
  String? _url;
  String _name = '';
  String _phone = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final url = await ProfileService.profilePictureUrl();
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _url = url;
      _name = prefs.getString('name') ?? '';
      _phone = prefs.getString('phone_number') ?? '';
    });
  }

  Future<void> _openMenu() async {
    if (_busy) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('ถ่ายรูป'),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('เลือกจากคลังรูป'),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            if (_url != null)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('ลบรูปโปรไฟล์', style: TextStyle(color: Colors.red)),
                onTap: () => Navigator.pop(context, 'delete'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'delete') {
      await _delete();
    } else {
      await _upload(choice == 'camera' ? ImageSource.camera : ImageSource.gallery);
    }
  }

  Future<void> _upload(ImageSource source) async {
    final String? path;
    try {
      path = await ProfileAvatarCard.pickImage(source);
    } catch (error) {
      if (mounted) _message('เปิดกล้องหรือคลังรูปไม่ได้ ตรวจสิทธิ์ของแอปในการตั้งค่าเครื่อง');
      return;
    }
    if (path == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final url = await ProfileService.uploadAvatar(path);
      if (!mounted) return;
      setState(() => _url = url);
      _message('เปลี่ยนรูปโปรไฟล์แล้ว');
    } catch (error) {
      if (mounted) showAppError(context, error, onRetry: () => _upload(source));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ลบรูปโปรไฟล์?'),
        content: const Text('รูปจะถูกลบออกจากบัญชีของคุณ'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('ลบรูป', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ProfileService.deleteAvatar();
      if (!mounted) return;
      setState(() => _url = null);
      _message('ลบรูปโปรไฟล์แล้ว');
    } catch (error) {
      if (mounted) showAppError(context, error, onRetry: _delete);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final url = _url;
    return Card(
      key: const Key('profile_avatar_card'),
      color: context.bp.surface,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            GestureDetector(
              key: const Key('profile_avatar'),
              onTap: _openMenu,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircleAvatar(
                    radius: 34,
                    backgroundColor: Colors.grey[300],
                    foregroundImage: url == null ? null : NetworkImage(url),
                    onForegroundImageError: url == null ? null : (_, __) {},
                    child: const Icon(Icons.person, size: 38, color: Colors.white),
                  ),
                  if (_busy)
                    const SizedBox(width: 68, height: 68, child: CircularProgressIndicator(strokeWidth: 3)),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_name.isEmpty ? 'บัญชีของฉัน' : _name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  if (_phone.isNotEmpty)
                    Text(_phone, style: TextStyle(color: context.bp.muted)),
                  TextButton.icon(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: context.bp.text),
                    onPressed: _busy ? null : _openMenu,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(url == null ? 'เพิ่มรูปโปรไฟล์' : 'เปลี่ยนรูปโปรไฟล์'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
