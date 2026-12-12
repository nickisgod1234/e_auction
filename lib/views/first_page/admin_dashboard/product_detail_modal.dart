import 'package:flutter/material.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:e_auction/services/product_approval_service.dart';
import 'package:e_auction/services/seller_phone_resolver.dart';
import 'package:e_auction/views/first_page/widgets/image_cache_size.dart';

class ProductDetailModal extends StatelessWidget {
  final ProductQuotation product;

  /// เบอร์ที่หน้าอนุมัติเติมมาให้ ใช้เมื่อ ERP ไม่ส่ง phone มา
  final String? resolvedPhone;

  /// หน้าอนุมัติส่งตัวสั่งอนุมัติ/ปฏิเสธจริงมาให้ (status = approved / rejected)
  /// หน้าที่เรียกต้องส่งผลไปเซิร์ฟเวอร์และรีเฟรชรายการเอง · ถ้าไม่ส่งมา จะไม่แสดงปุ่มอนุมัติ/ปฏิเสธ
  final Future<void> Function(String status, String comment)? onDecision;

  const ProductDetailModal({
    super.key,
    required this.product,
    this.resolvedPhone,
    this.onDecision,
  });

  String get _phone => SellerPhoneResolver.display(
        product,
        resolvedPhone == null ? {} : {product.quotationId: resolvedPhone!},
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      padding: EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Expanded(
                child: Text(
                  'รายละเอียดสินค้า',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close),
              ),
            ],
          ),
          Divider(),
          
          // Content
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ข้อมูลทั่วไป
                  _buildSection(
                    'ข้อมูลทั่วไป',
                    [
                      _buildInfoRow('รหัส', product.sequence ?? '-'),
                      _buildInfoRow('ชื่อสินค้า', product.description ?? '-'),
                      _buildInfoRow('รายละเอียด', product.additionalNotes ?? '-'),
                      _buildInfoRow('หมายเหตุ', _getNotes()),
                      _buildInfoRow('ประเภท', product.typeDescription ?? 'ไม่ระบุ'),
                      _buildInfoRow('เบอร์โทร', _phone),
                      _buildInfoRow('สถานะ', product.statusText),
                    ],
                  ),
                  
                  SizedBox(height: 16),
                  
                  // ข้อมูลการประมูล
                  _buildSection(
                    'ข้อมูลการประมูล',
                    [
                      _buildInfoRow('ราคาเริ่มต้น', product.formattedPrice),
                      _buildInfoRow('ขั้นต่ำเพิ่ม', product.formattedMinIncrement),
                      _buildInfoRow('วันที่เริ่ม', _formatDate(product.auctionStartDate)),
                      _buildInfoRow('วันที่สิ้นสุด', _formatDate(product.auctionEndDate)),
                    ],
                  ),
                  
                  SizedBox(height: 16),
                  
                  // รูปภาพ
                  _buildImageSection(context),
                ],
              ),
            ),
          ),
          
          // Action Buttons
          if (product.canApprove && onDecision != null) ...[
            Divider(),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('detail_reject'),
                    onPressed: () => _showApprovalDialog(context, 'rejected'),
                    icon: Icon(Icons.close, color: context.bp.bad),
                    label: Text('ปฏิเสธ', style: TextStyle(color: context.bp.bad)),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    key: const ValueKey('detail_approve'),
                    onPressed: () => _showApprovalDialog(context, 'approved'),
                    icon: Icon(Icons.check),
                    label: Text('อนุมัติ'),
                    style: ElevatedButton.styleFrom(backgroundColor: context.bp.ok, foregroundColor: context.bp.isDark ? context.bp.bg : context.bp.surface),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSection(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: activePalette.primary,
          ),
        ),
        SizedBox(height: 8),
        Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: activePalette.bg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: activePalette.line),
          ),
          child: Column(
            children: children,
          ),
        ),
      ],
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              '$label:',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: activePalette.muted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(color: activePalette.text),
            ),
          ),
        ],
      ),
    );
  }


  Widget _buildImageSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'รูปภาพ',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: context.bp.primary,
          ),
        ),
        SizedBox(height: 8),
        Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.bp.bg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: context.bp.line),
          ),
          child: product.imageUrls.isEmpty
              ? Text(
                  'ไม่มีรูปภาพ',
                  style: TextStyle(color: context.bp.muted),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: product.imageUrls.map((imageUrl) {
                    return GestureDetector(
                      onTap: () => _showImageDialog(context, imageUrl),
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: context.bp.line),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: CachedNetworkImage(

                            imageUrl: imageUrl,
                            memCacheWidth: imageCacheWidth(),
                            fit: BoxFit.cover,
                            placeholder: (context, url) => Container(
                              color: context.bp.surfaceAlt,
                              child: Center(
                                child: SizedBox(
                                  width: 30,
                                  height: 30,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              ),
                            ),
                            errorWidget: (context, url, error) {
                              return Container(
                                color: context.bp.surfaceAlt,
                                child: Icon(Icons.image_not_supported, color: context.bp.faint),
                              );
                            },
                            fadeInDuration: const Duration(milliseconds: 200),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
        ),
      ],
    );
  }

  String _getNotes() {
    if (product.itemNote != null && product.itemNote!.isNotEmpty) {
      return product.itemNote!;
    }
    return '-';
  }

  String _formatDate(String? dateString) {
    if (dateString == null || dateString.isEmpty) return '-';
    try {
      final date = DateTime.parse(dateString);
      return '${date.day}/${date.month}/${date.year}';
    } catch (e) {
      return dateString;
    }
  }

  void _showImageDialog(BuildContext context, String imageUrl) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            // รูปภาพขนาดใหญ่
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 3.0,
                child: CachedNetworkImage(

                  imageUrl: imageUrl,
                  memCacheWidth: imageCacheWidth(),
                  fit: BoxFit.contain,
                  placeholder: (context, url) => Container(
                    width: 300,
                    height: 300,
                    color: Colors.grey[800],
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(color: Colors.grey[400]),
                          SizedBox(height: 16),
                          Text('กำลังโหลดรูปภาพ...', style: TextStyle(color: Colors.white, fontSize: 16)),
                        ],
                      ),
                    ),
                  ),
                  errorWidget: (context, url, error) => Container(
                    width: 300,
                    height: 300,
                    color: Colors.grey[800],
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.image_not_supported, color: context.bp.faint, size: 64),
                        SizedBox(height: 16),
                        Text('ไม่สามารถโหลดรูปภาพได้', style: TextStyle(color: context.bp.faint, fontSize: 16)),
                      ],
                    ),
                  ),
                  fadeInDuration: const Duration(milliseconds: 200),
                ),
              ),
            ),
            // ปุ่มปิด
            Positioned(
              top: 16,
              right: 16,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(
                    Icons.close,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showApprovalDialog(BuildContext modalContext, String status) {
    final approve = status == 'approved';
    // ไม่ dispose เอง เพราะช่องกรอกยังอยู่บนจอระหว่างป๊อปอัปกำลังปิด (ปล่อยให้ GC เก็บ)
    final commentController = TextEditingController();
    String? error;
    showDialog(
      context: modalContext,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(approve ? 'อนุมัติสินค้า' : 'ปฏิเสธสินค้า'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ชื่อสินค้า: ${product.description ?? '-'}'),
                SizedBox(height: 8),
                Text('เบอร์โทร: $_phone'),
                SizedBox(height: 8),
                Text('ราคาเริ่มต้น: ${product.formattedPrice}'),
                SizedBox(height: 12),
                TextField(
                  key: const ValueKey('detail_decision_comment'),
                  controller: commentController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: approve ? 'หมายเหตุ (ไม่บังคับ)' : 'เหตุผลที่ปฏิเสธ *',
                    border: const OutlineInputBorder(),
                    errorText: error,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('ยกเลิก'),
            ),
            ElevatedButton(
              key: const ValueKey('detail_decision_confirm'),
              onPressed: () {
                final comment = commentController.text.trim();
                // เซิร์ฟเวอร์บังคับให้ปฏิเสธต้องมีเหตุผล ตรวจก่อนส่งจะได้ไม่เสียรอบ
                if (!approve && comment.isEmpty) {
                  setDialogState(() => error = 'กรุณาใส่เหตุผลที่ปฏิเสธ');
                  return;
                }
                Navigator.pop(dialogContext);
                Navigator.pop(modalContext); // ปิดหน้ารายละเอียดด้วย
                // หน้าอนุมัติส่งผลไปเซิร์ฟเวอร์ แจ้งผล และโหลดรายการใหม่
                onDecision?.call(status, comment);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: approve ? modalContext.bp.ok : modalContext.bp.bad,
              ),
              child: Text(approve ? 'อนุมัติ' : 'ปฏิเสธ'),
            ),
          ],
        ),
      ),
    );
  }
}
