// แอดมิน: สินค้าเดิมที่นำเข้าแบบไม่ทราบผู้ขาย → ตั้งผู้ขายด้วยเลขสมาชิก (ทาง cm-api · กล่อง SU SA ของ flow ขั้น 6 · gaps ข้อ 11)
// ตั้งได้ครั้งเดียว · สินค้าที่อนุมัติแล้วเซิร์ฟเวอร์ส่งให้ ERP ต่อเอง
import 'package:flutter/material.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/admin/admin_product_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_widgets.dart';
import 'package:e_auction/views/first_page/widgets/auction_image_widget.dart';

class AdminUnresolvedSellerPage extends StatefulWidget {
  const AdminUnresolvedSellerPage({super.key, this.service = const AdminProductService()});

  final AdminProductService service;

  @override
  State<AdminUnresolvedSellerPage> createState() => _AdminUnresolvedSellerPageState();
}

class _AdminUnresolvedSellerPageState extends State<AdminUnresolvedSellerPage> {
  List<UnresolvedProduct> _rows = [];
  bool _loading = true;
  Object? _error;
  String _status = 'approved';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _rows.isEmpty;
      _error = null;
    });
    try {
      final rows = await widget.service.unresolvedSellers(status: _status);
      if (mounted) setState(() => _rows = rows);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _rows = [];
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _assign(UnresolvedProduct p) async {
    final value = await promptAdminText(
      context,
      title: 'ตั้งผู้ขาย',
      message: '${p.title}\nกรอกเลขสมาชิกของผู้ขาย (ดูได้ในเมนูสมาชิก) · ตั้งได้ครั้งเดียว',
      label: 'เลขสมาชิก',
      confirm: 'ตั้งผู้ขาย',
      digitsOnly: true,
      maxLength: 10,
      validator: (v) => int.tryParse(v) == null ? 'กรุณากรอกเลขสมาชิก' : null,
    );
    if (value == null || !mounted) return;
    try {
      final saved = await widget.service.assignSeller(p.productId, int.parse(value));
      if (!mounted) return;
      showAdminDone(context, saved.sellerName.isEmpty ? 'ตั้งผู้ขายแล้ว' : 'ตั้งผู้ขายเป็น ${saved.sellerName} แล้ว');
      await _load();
    } catch (error) {
      if (mounted) showAppError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    return Scaffold(
      appBar: AppBar(title: const Text('สินค้าไม่ทราบผู้ขาย')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: AdminFilterBar<String>(
            value: _status,
            options: const {'approved': 'อนุมัติแล้ว', 'pending': 'รออนุมัติ', 'rejected': 'ไม่อนุมัติ'},
            onChanged: (v) {
              setState(() => _status = v ?? 'approved');
              _load();
            },
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? AdminMessage.error(_error!, onRetry: _load)
                    : _rows.isEmpty
                        ? const AdminMessage(icon: Icons.task_alt, text: 'ไม่มีสินค้าที่ไม่ทราบผู้ขาย')
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: _rows.length,
                            separatorBuilder: (_, __) => Divider(height: 1, color: bp.line),
                            itemBuilder: (context, i) {
                              final p = _rows[i];
                              return ListTile(
                                key: ValueKey('unresolved-${p.productId}'),
                                leading: ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: AuctionImageWidget(
                                    imagePath: p.images.isEmpty ? 'assets/images/noimage.jpg' : p.images.first,
                                    width: 52,
                                    height: 52,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                title: Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: bp.text)),
                                subtitle: Text('ประมูล #${p.auctionId} · ${p.type} · ปิด ${adminDate(p.endsAt)}',
                                    style: TextStyle(color: bp.muted, fontSize: 12)),
                                trailing: TextButton(onPressed: () => _assign(p), child: const Text('ตั้งผู้ขาย')),
                              );
                            },
                          ),
          ),
        ),
      ]),
    );
  }
}
