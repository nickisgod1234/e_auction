import 'dart:io';
import 'package:e_auction/theme/bid_palette.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/services/product_approval_service.dart';
import 'package:e_auction/services/product_cm.dart';
import 'package:e_auction/views/first_page/add_auction_page/widget_add/add_auction_widgets.dart';
import 'package:e_auction/views/first_page/widgets/image_cache_size.dart';

/// แก้สินค้าที่ลงขายแล้ว (ทาง cm-api · ED)
///
/// - ส่งเฉพาะช่องที่เปลี่ยน · รูปรวม 1–5 รูป (รูปเดิมที่เก็บไว้ + รูปใหม่)
/// - แก้แล้วกลับไปรออนุมัติเสมอ (เซิร์ฟเวอร์ตั้งให้) จึงบอกผู้ขายก่อนบันทึก
/// - เซิร์ฟเวอร์ตรวจซ้ำว่ายังแก้ได้ ถ้ามีคนเสนอราคาระหว่างแก้ จะได้ข้อความไทยจากเซิร์ฟเวอร์
class EditProductPage extends StatefulWidget {
  const EditProductPage({super.key, required this.product});

  final ProductQuotation product;

  /// ตัวเลือกรูป (test เปลี่ยนได้) → path ไฟล์ในเครื่อง หรือ null ถ้ายกเลิก
  static Future<String?> Function(ImageSource source) pickImage = _pick;

  /// ตัวเลือกวันเวลา (test เปลี่ยนได้)
  static Future<DateTime?> Function(BuildContext context, DateTime initial) pickDateTime = _pickDateTime;

  static Future<String?> _pick(ImageSource source) async =>
      (await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 85))?.path;

  static Future<DateTime?> _pickDateTime(BuildContext context, DateTime initial) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 90)),
    );
    if (date == null || !context.mounted) return null;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  @override
  State<EditProductPage> createState() => _EditProductPageState();
}

class _EditProductPageState extends State<EditProductPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _detail;
  late final TextEditingController _notes;
  late final TextEditingController _price;
  late final TextEditingController _stepOrQty;
  late List<String> _keep; // URL รูปเดิมที่เก็บไว้
  final List<String> _added = []; // path รูปใหม่
  DateTime? _start;
  DateTime? _end;
  bool _saving = false;

  ProductQuotation get _p => widget.product;
  bool get _as03 => _p.typeCode == 'AS03';

  static final _sendFormat = DateFormat('yyyy-MM-dd HH:mm:ss');
  static final _showFormat = DateFormat('dd/MM/yyyy HH:mm');

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: _p.description ?? '');
    _detail = TextEditingController(text: _p.detail ?? '');
    _notes = TextEditingController(text: _p.itemNote ?? '');
    _price = TextEditingController(text: _num(_p.starPrice));
    _stepOrQty = TextEditingController(text: _as03 ? '${_p.quantityTotal ?? ''}' : _num(_p.minimumIncrease));
    _keep = List.of(_p.imageUrls);
    _start = _p.startsAt?.toLocal();
    _end = DateTime.tryParse(_p.auctionEndDate ?? '')?.toLocal();
  }

  @override
  void dispose() {
    for (final c in [_title, _detail, _notes, _price, _stepOrQty]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _num(double? v) => v == null ? '' : (v == v.roundToDouble() ? '${v.round()}' : '$v');

  int get _imageCount => _keep.length + _added.length;

  Future<void> _addImage() async {
    if (_imageCount >= 5) {
      _snack('ใส่รูปได้ไม่เกิน 5 รูป');
      return;
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('ถ่ายรูป'),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('เลือกจากคลังรูป'),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
        ]),
      ),
    );
    if (source == null) return;
    try {
      final path = await EditProductPage.pickImage(source);
      if (path != null && mounted) setState(() => _added.add(path));
    } catch (_) {
      _snack('เปิดกล้องหรือคลังรูปไม่ได้ ตรวจสิทธิ์ของแอปในการตั้งค่าเครื่อง');
    }
  }

  Future<void> _pickDate(bool isStart) async {
    final initial = (isStart ? _start : _end) ?? DateTime.now().add(const Duration(hours: 1));
    final picked = await EditProductPage.pickDateTime(context, initial);
    if (picked == null || !mounted) return;
    setState(() => isStart ? _start = picked : _end = picked);
  }

  /// ข้อความผิดของฟอร์ม (null = ผ่าน) · ตรวจเบื้องต้น เซิร์ฟเวอร์ตรวจซ้ำ
  String? _check() {
    if (_imageCount < 1 || _imageCount > 5) return 'สินค้าต้องมีรูป 1–5 รูป';
    final start = _start, end = _end;
    if (start == null || end == null) return 'กรุณาเลือกวันเวลาเริ่มและสิ้นสุด';
    if (!end.isAfter(start)) return 'เวลาสิ้นสุดต้องหลังเวลาเริ่ม';
    if (!end.isAfter(ServerClock.now())) return 'เวลาสิ้นสุดต้องยังไม่ผ่านไป';
    final startChanged = _sendFormat.format(start) != _original(_p.startsAt);
    if (startChanged && start.isBefore(ServerClock.now().subtract(const Duration(minutes: 10)))) {
      return 'เวลาเริ่มต้องไม่ย้อนหลัง';
    }
    return null;
  }

  String? _original(DateTime? d) => d == null ? null : _sendFormat.format(d.toLocal());

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final error = _check();
    if (error != null) {
      _snack(error);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('บันทึกการแก้ไข?'),
        content: const Text('สินค้าจะกลับไปรอเจ้าหน้าที่อนุมัติใหม่ก่อนขึ้นหน้าประมูล\n\n'
            '${AddAuctionWidgets.shippingNotIncludedText}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('บันทึก')),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    String? changed(TextEditingController c, String? before) =>
        c.text.trim() == (before ?? '').trim() ? null : c.text.trim();
    num? changedNum(TextEditingController c, num? before) {
      final v = num.tryParse(c.text.trim());
      return (v == null || v == before) ? null : v;
    }

    final start = _sendFormat.format(_start!);
    final end = _sendFormat.format(_end!);
    final imagesChanged = _added.isNotEmpty || _keep.length != _p.imageUrls.length;
    setState(() => _saving = true);
    try {
      await ProductCm.update(
        _p.quotationId,
        title: changed(_title, _p.description),
        description: changed(_detail, _p.detail),
        notes: changed(_notes, _p.itemNote),
        startPrice: changedNum(_price, _p.starPrice),
        step: _as03 ? null : changedNum(_stepOrQty, _p.minimumIncrease),
        quantity: _as03 ? changedNum(_stepOrQty, _p.quantityTotal)?.toInt() : null,
        startsAt: start == _original(_p.startsAt) ? null : start,
        endsAt: end == _original(DateTime.tryParse(_p.auctionEndDate ?? '')) ? null : end,
        keepImages: imagesChanged ? _keep : null,
        newImages: _added,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _snack(String text) => ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  InputDecoration _deco(String label) =>
      InputDecoration(labelText: label, border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)));

  String? _required(String? v, String name) => (v == null || v.trim().isEmpty) ? 'กรุณากรอก$name' : null;

  String? _positive(String? v, String name) {
    final n = num.tryParse(v?.trim() ?? '');
    return (n == null || n < 1) ? '$nameต้องเป็นตัวเลขตั้งแต่ 1 ขึ้นไป' : null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.bp.bg,
      appBar: AppBar(
        title: const Text('แก้ไขสินค้า', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        elevation: 0,
      ),
      body: AbsorbPointer(
        absorbing: _saving,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.orange.withOpacity(0.08), borderRadius: BorderRadius.circular(8)),
                child: const Text('แก้แล้วสินค้าจะกลับไปรอเจ้าหน้าที่อนุมัติใหม่ · เปลี่ยนประเภทประมูลไม่ได้',
                    style: TextStyle(fontSize: 12)),
              ),
              const SizedBox(height: 16),
              _images(),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('edit_title'),
                controller: _title,
                maxLength: 200,
                decoration: _deco('ชื่อสินค้า *'),
                validator: (v) => _required(v, 'ชื่อสินค้า'),
              ),
              const SizedBox(height: 8),
              TextFormField(controller: _detail, maxLines: 4, maxLength: 5000, decoration: _deco('รายละเอียด')),
              const SizedBox(height: 8),
              TextFormField(controller: _notes, maxLines: 2, maxLength: 2000, decoration: _deco('หมายเหตุ')),
              const SizedBox(height: 8),
              TextFormField(
                key: const Key('edit_price'),
                controller: _price,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: _deco(_as03 ? 'ราคาเหมาทั้งหมด (บาท) *' : 'ราคาเริ่มต้น (บาท) *'),
                validator: (v) => _positive(v, 'ราคา'),
              ),
              const SizedBox(height: 8),
              AddAuctionWidgets.buildShippingNotIncludedNote(),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('edit_step_or_qty'),
                controller: _stepOrQty,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: _deco(_as03 ? 'จำนวนทั้งหมด (ชิ้น) *' : 'ขั้นต่ำการเพิ่ม/ลดราคา (บาท) *'),
                validator: (v) => _positive(v, _as03 ? 'จำนวน' : 'ขั้นต่ำ'),
              ),
              const SizedBox(height: 12),
              _dateTile('เริ่มประมูล', _start, () => _pickDate(true)),
              _dateTile('สิ้นสุดประมูล', _end, () => _pickDate(false)),
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  key: const Key('edit_save'),
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white),
                  child: _saving
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('บันทึกการแก้ไข'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dateTile(String label, DateTime? value, VoidCallback onTap) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event),
        title: Text(label),
        subtitle: Text(value == null ? 'ยังไม่ได้เลือก' : _showFormat.format(value)),
        trailing: const Icon(Icons.edit_calendar_outlined),
        onTap: onTap,
      );

  Widget _images() {
    Widget tile(Widget image, VoidCallback onRemove) => Stack(children: [
          ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 84, height: 84, child: image)),
          Positioned(
            right: 0,
            top: 0,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                padding: const EdgeInsets.all(2),
                child: const Icon(Icons.close, size: 16, color: Colors.white),
              ),
            ),
          ),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('รูปสินค้า ($_imageCount/5)', style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final url in _keep)
          tile(
              Image.network(url,
                  cacheWidth: imageCacheWidth(84),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(color: context.bp.surfaceAlt, child: const Icon(Icons.broken_image))),
              () => setState(() => _keep.remove(url))),
        for (final path in _added)
          tile(Image.file(File(path), fit: BoxFit.cover, cacheWidth: imageCacheWidth(84),
                  errorBuilder: (_, __, ___) => Container(color: context.bp.surfaceAlt, child: const Icon(Icons.image))),
              () => setState(() => _added.remove(path))),
        if (_imageCount < 5)
          InkWell(
            key: const Key('edit_add_image'),
            onTap: _addImage,
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(border: Border.all(color: context.bp.line), borderRadius: BorderRadius.circular(8)),
              child: const Icon(Icons.add_a_photo_outlined),
            ),
          ),
      ]),
    ]);
  }
}
