import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/services/my_products_service.dart';
import 'package:e_auction/services/product_cm.dart';
import 'package:e_auction/views/first_page/my_products_page/edit_product_page.dart';
import 'package:e_auction/services/product_approval_service.dart';
import 'package:e_auction/services/product_status_notifier.dart';
import 'package:e_auction/views/first_page/auction_page/my_auctions_page.dart';
import 'package:e_auction/views/first_page/chat_page/chat_page.dart';
import 'package:flutter/material.dart';
import 'package:e_auction/views/first_page/widgets/image_cache_size.dart';

/// หน้าแสดงสินค้าที่ผู้ใช้ลงประมูลไว้เอง พร้อมสถานะการอนุมัติจากเจ้าหน้าที่
///
/// [embedded] = แสดงเป็นแท็บในหน้าแรก (แตะ "ของฉัน" บนแถบล่าง) แถบล่างยังอยู่ จึงไม่มีปุ่มย้อนกลับ
/// ส่วนทางเข้าอื่น (แตะแจ้งเตือน) ยังเปิดเป็นหน้าใหม่ที่มีปุ่มย้อนกลับเหมือนเดิม
class MyProductsPage extends StatefulWidget {
  const MyProductsPage({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<MyProductsPage> createState() => _MyProductsPageState();
}

class _MyProductsPageState extends State<MyProductsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  List<ProductQuotation> _products = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadProducts();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final products = await MyProductsService.getMyProducts();

      // เก็บสถานะล่าสุดไว้ให้ตัวเฝ้าดูใช้เทียบ จะได้แจ้งเตือนเมื่อผลอนุมัติเปลี่ยน
      await ProductStatusNotifier.recordSnapshot(products);

      if (!mounted) return;
      setState(() {
        _products = products;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = AppError.from(e).kind == AppErrorKind.unknown
            ? e.toString().replaceFirst('Exception: ', '')
            : AppError.from(e).message;
        _isLoading = false;
      });
    }
  }

  /// status: null/0 รออนุมัติ, 1 อนุมัติแล้ว, 2 ปฏิเสธ
  List<ProductQuotation> _byStatus(int? status) {
    if (status == null) return _products;
    if (status == 0) {
      return _products
          .where((p) => p.status == null || p.status == 0)
          .toList();
    }
    return _products.where((p) => p.status == status).toList();
  }

  Color _statusColor(ProductQuotation product) {
    switch (product.statusColor) {
      case 'green':
        return context.bp.ok;
      case 'red':
        return context.bp.bad;
      case 'grey':
        return context.bp.muted;
      default:
        return context.bp.warn;
    }
  }

  IconData _statusIcon(ProductQuotation product) {
    switch (product.status) {
      case 1:
        return Icons.check_circle;
      case 2:
        return Icons.cancel;
      case 3:
        return Icons.inventory_2_outlined;
      default:
        return Icons.schedule;
    }
  }

  String _statusHint(ProductQuotation product) {
    // ถ้า ERP ส่งเหตุผลจริงมาแล้ว ไม่ต้องไล่ผู้ใช้ไปถามในแชทอีก
    // แต่ข้อความสำเร็จรูปไม่นับ เพราะอ่านแล้วก็ยังไม่รู้เหตุผล
    final hasComment = product.meaningfulApprovalComment != null;

    switch (product.status) {
      case 1:
        return 'พร้อมเข้าร่วมประมูลตามวันและเวลาที่กำหนด';
      case 3:
        return 'ปิดการขายแล้ว';
      case 2:
        return hasComment
            ? 'สินค้าไม่ผ่านการอนุมัติ ดูเหตุผลจากเจ้าหน้าที่ด้านล่าง'
            : 'สินค้าไม่ผ่านการอนุมัติ สอบถามเหตุผลได้ที่แชทกับเจ้าหน้าที่';
      default:
        return 'เจ้าหน้าที่กำลังตรวจสอบ จะแจ้งผลทางแชทเมื่อพิจารณาเสร็จ';
    }
  }

  /// ERP ส่งบางฟิลด์มาเป็นวันที่เปล่าๆ (2025-10-16) จึงไม่แสดงเวลาให้เข้าใจผิด
  String _formatDate(String? raw) {
    final value = raw?.trim() ?? '';
    final date = DateTime.tryParse(value);
    if (date == null) return '-';

    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final formatted = '$day/$month/${local.year}';

    final hasTime = value.contains(' ') || value.contains('T');
    if (!hasTime) return formatted;

    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$formatted $hour:$minute';
  }

  void _openChat() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => ChatPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.bp.bg,
      appBar: AppBar(
        title: const Text(
          'สินค้าของฉัน',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        elevation: 0,
        shadowColor: Colors.transparent,
        leading: widget.embedded ? null : const BackButton(),
        automaticallyImplyLeading: !widget.embedded,
        actions: [
          IconButton(
            tooltip: 'ประวัติการประมูล',
            icon: Icon(Icons.history, color: context.bp.onHeader, size: 22),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const MyAuctionsPage(),
                ),
              );
            },
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: context.bp.onHeader, size: 20),
            onPressed: _loadProducts,
          ),
        ],
      ),
      body: Column(
        children: [
          _buildTabBar(),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildList(null),
                _buildList(0),
                _buildList(1),
                _buildList(2),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    final bp = context.bp;
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: bp.surface,
        borderRadius: BorderRadius.circular(bp.radius),
        border: Border.all(color: bp.line),
        boxShadow: bp.shadow,
      ),
      child: TabBar(
        controller: _tabController,
        labelColor: bp.onPrimary,
        unselectedLabelColor: bp.muted,
        indicator: bp.buttonDecoration(),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelPadding: const EdgeInsets.symmetric(horizontal: 2),
        tabs: [
          _buildTab('ทั้งหมด', _byStatus(null).length),
          _buildTab('รออนุมัติ', _byStatus(0).length),
          _buildTab('อนุมัติแล้ว', _byStatus(1).length),
          _buildTab('ปฏิเสธ', _byStatus(2).length),
        ],
      ),
    );
  }

  /// แท็บ: ชื่อบรรทัดเดียว (ย่อตัวอักษรเองถ้าจอแคบ) และจำนวนอยู่บรรทัดล่างเสมอ ไม่ถูกตัด
  Widget _buildTab(String label, int count) {
    return Tab(
      key: ValueKey('tab_$label'),
      height: 52,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$count',
            maxLines: 1,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _buildList(int? status) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return _buildMessageState(
        icon: Icons.wifi_off,
        title: 'โหลดข้อมูลไม่สำเร็จ',
        subtitle: _errorMessage!,
        action: TextButton.icon(
          onPressed: _loadProducts,
          icon: const Icon(Icons.refresh),
          label: const Text('ลองใหม่'),
        ),
      );
    }

    final products = _byStatus(status);
    if (products.isEmpty) {
      return _buildMessageState(
        icon: Icons.inventory_2_outlined,
        title: status == null
            ? 'คุณยังไม่ได้ลงสินค้าประมูล'
            : 'ไม่มีสินค้าในสถานะนี้',
        subtitle: status == null
            ? 'ลงสินค้าประมูลได้จากเมนู "ลงขาย" บนแถบล่าง'
            : 'ลองดูแท็บอื่นเพื่อตรวจสอบสถานะสินค้าของคุณ',
      );
    }

    return RefreshIndicator(
      onRefresh: _loadProducts,
      child: ListView.builder(
        // เผื่อที่ใต้รายการเท่าแถบล่าง (ตอนเป็นแท็บในหน้าแรก) หรือขอบล่างของจอ ไม่ให้การ์ดสุดท้ายถูกบัง
        padding: EdgeInsets.only(left: 12, right: 12, bottom: 20 + MediaQuery.paddingOf(context).bottom),
        itemCount: products.length,
        itemBuilder: (context, index) => _buildProductCard(products[index]),
      ),
    );
  }

  Widget _buildMessageState({
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? action,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 64, color: context.bp.faint),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: context.bp.muted),
            ),
            if (action != null) ...[
              const SizedBox(height: 12),
              action,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProductCard(ProductQuotation product) {
    final statusColor = _statusColor(product);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildThumbnail(product),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.description?.trim().isNotEmpty ?? false
                            ? product.description!.trim()
                            : 'ไม่ระบุชื่อสินค้า',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _buildStatusChip(product, statusColor),
                      const SizedBox(height: 6),
                      Text(
                        'ราคาเริ่มต้น ${product.formattedPrice}',
                        style: TextStyle(
                          fontSize: 13,
                          color: context.bp.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _buildInfoRow('รหัสรายการ', '#${product.quotationId}'),
            _buildInfoRow('วันที่ลงสินค้า', _formatDate(product.createdAt)),
            _buildInfoRow(
              'ช่วงประมูล',
              '${_formatDate(product.auctionStartDate)} - '
                  '${_formatDate(product.auctionEndDate)}',
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _statusHint(product),
                style: TextStyle(fontSize: 12, color: context.bp.text),
              ),
            ),
            if (product.meaningfulApprovalComment != null) ...[
              const SizedBox(height: 8),
              _buildApprovalComment(
                product.meaningfulApprovalComment!,
                statusColor,
              ),
            ],
            if (product.status == 1 || product.status == 2) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _openChat,
                  icon: const Icon(Icons.chat_bubble_outline, size: 16),
                  label: const Text('ดูข้อความจากเจ้าหน้าที่'),
                ),
              ),
            ],
            if (product.fromCmApi) _buildOwnerActions(product),
          ],
        ),
      ),
    );
  }

  /// ปุ่มแก้/ยกเลิกของเจ้าของ (ทาง cm-api · ED CX) แสดงเฉพาะเมื่อทำได้ · ทำไม่ได้บอกเหตุผล
  Widget _buildOwnerActions(ProductQuotation product) {
    final now = ServerClock.now();
    final canEdit = product.canEditAt(now);
    final canCancel = product.canCancel;
    final reason = product.lockReasonAt(now);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (reason != null)
            Text(reason,
                key: ValueKey('lock_reason_${product.quotationId}'),
                style: TextStyle(fontSize: 12, color: context.bp.muted)),
          if (canEdit || canCancel)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (canCancel)
                  TextButton.icon(
                    key: ValueKey('cancel_${product.quotationId}'),
                    onPressed: () => _cancel(product),
                    style: TextButton.styleFrom(foregroundColor: context.bp.bad),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('ยกเลิกการขาย'),
                  ),
                if (canEdit)
                  TextButton.icon(
                    key: ValueKey('edit_${product.quotationId}'),
                    onPressed: () => _edit(product),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('แก้ไข'),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _edit(ProductQuotation product) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (context) => EditProductPage(product: product)),
    );
    if (saved != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('บันทึกการแก้ไขแล้ว สินค้ารอเจ้าหน้าที่อนุมัติใหม่')));
    await _loadProducts();
  }

  Future<void> _cancel(ProductQuotation product) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ยกเลิกการขายสินค้านี้?'),
        content: Text('"${product.description ?? 'สินค้า #${product.quotationId}'}" จะหายจากหน้าประมูลและรายการของคุณ'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ไม่ยกเลิก')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('ยืนยันยกเลิก', style: TextStyle(color: context.bp.bad)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ProductCm.cancel(product.quotationId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ยกเลิกการขายแล้ว')));
    } catch (e) {
      if (mounted) showAppError(context, e);
    }
    // โหลดใหม่ทั้งสำเร็จและไม่สำเร็จ (เช่น มีคนเสนอราคาระหว่างนั้น ปุ่มจะหายตามสถานะจริง)
    if (mounted) await _loadProducts();
  }

  /// เหตุผลที่เจ้าหน้าที่กรอกตอนพิจารณา แสดงเฉพาะใบที่มีค่าจริง
  ///
  /// เก็บไว้ที่ ERP จึงไม่หายไปแม้ผู้ใช้ลบแชทหรือลงแอปใหม่
  Widget _buildApprovalComment(String comment, Color statusColor) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.bp.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: statusColor.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.support_agent, size: 14, color: statusColor),
              const SizedBox(width: 4),
              Text(
                'ความเห็นจากเจ้าหน้าที่',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: statusColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            comment,
            style: TextStyle(fontSize: 12, color: context.bp.text),
          ),
        ],
      ),
    );
  }

  Widget _buildThumbnail(ProductQuotation product) {
    final imageUrls = product.imageUrls;

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 80,
        height: 80,
        color: context.bp.surfaceAlt,
        child: imageUrls.isEmpty
            ? Icon(Icons.image_not_supported,
                color: context.bp.faint, size: 28)
            : Image.network(
                imageUrls.first,
                cacheWidth: imageCacheWidth(),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Icon(
                  Icons.broken_image,
                  color: context.bp.faint,
                  size: 28,
                ),
              ),
      ),
    );
  }

  Widget _buildStatusChip(ProductQuotation product, Color statusColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: statusColor.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: statusColor.withOpacity(0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_statusIcon(product), size: 14, color: statusColor),
          const SizedBox(width: 4),
          Text(
            product.statusText,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: statusColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: context.bp.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
