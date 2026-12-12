// หน้าอนุมัติสินค้า: อนุมัติ/ปฏิเสธ ส่ง ERP และป๊อปอัปยืนยัน · แยกจากหน้าหลักใน L2
part of '../product_approval_page.dart';

extension _ApprovalFlow on _ProductApprovalPageState {
  Future<void> _approveProduct(
    ProductQuotation product,
    String status, {
    bool sendToErp = false,
    Map<String, dynamic>? erpItemPayload,
    String? comment,
  }) async {
    try {
      final trimmedComment = comment?.trim() ?? '';
      final response = await _productApprovalService.approveProduct(
        quotationId: product.quotationId,
        status: status,
        comment: trimmedComment.isNotEmpty
            ? trimmedComment
            : (status == 'approved' ? 'อนุมัติโดย admin' : 'ปฏิเสธโดย admin'),
      );

      if (response.status == 'success') {
        final baseMessage =
            status == 'approved' ? 'อนุมัติสินค้าสำเร็จ' : 'ปฏิเสธสินค้าสำเร็จ';

        // แจ้งผลเข้าแชทของผู้ลงสินค้า ถ้าล้มเหลวก็ไม่ย้อนผลการอนุมัติ
        // ทาง cm-api เซิร์ฟเวอร์ส่ง push + ข้อความเข้าห้องแชทของผู้ขายเองแล้ว (T12) แอปห้ามส่งซ้ำ
        // (ถ้าส่งจากแอป ข้อความจะเข้าห้องของแอดมินที่ถือ token แทน)
        final chatResult = CmApi.enabled
            ? SimpleApiResponse(success: true, message: '')
            : await _approvalChatNotifier.notifyOwner(
                product: product,
                status: status,
                adminUserId: _adminUserId,
                comment: trimmedComment.isEmpty ? null : trimmedComment,
              );

        if (status == 'approved' && sendToErp && erpItemPayload != null) {
          final erpResult = await _productApprovalService.submitItemsToErp(
            items: [erpItemPayload],
          );
          if (erpResult.success) {
            _showErpResultDialog(
              erpItemPayload,
              chatResult.success
                  ? '${erpResult.message}\n\nแจ้งผู้ลงสินค้าทางแชทแล้ว'
                  : '${erpResult.message}\n\nแจ้งทางแชทไม่สำเร็จ: ${chatResult.message}',
              title: 'อนุมัติสินค้าและส่งเข้า ERP สำเร็จ',
            );
          } else {
            _showErrorSnackBar(
              'อนุมัติสินค้าแล้ว แต่ส่งเข้า ERP ไม่สำเร็จ: ${erpResult.message}',
            );
          }
        } else if (chatResult.success) {
          _showSuccessSnackBar('$baseMessage และแจ้งผู้ลงสินค้าทางแชทแล้ว');
        } else {
          _showErrorSnackBar(
            '$baseMessage แต่แจ้งทางแชทไม่สำเร็จ: ${chatResult.message}',
          );
        }
        _loadProducts();
      } else {
        _showErrorSnackBar(response.message);
      }
    } catch (e) {
      _showErrorSnackBar('เกิดข้อผิดพลาดในการอนุมัติ: ${AppError.from(e).message}');
    }
  }

  Future<void> _submitToErpOnly(Map<String, dynamic> erpItemPayload) async {
    try {
      final result = await _productApprovalService.submitItemsToErp(
        items: [erpItemPayload],
      );
      if (result.success) {
        _showErpResultDialog(
          erpItemPayload,
          result.message,
          title: 'ส่งเข้า ERP สำเร็จ',
        );
      } else {
        _showErrorSnackBar('ส่งเข้า ERP ไม่สำเร็จ: ${result.message}');
      }
    } catch (e) {
      _showErrorSnackBar('เกิดข้อผิดพลาดในการส่งเข้า ERP: ${AppError.from(e).message}');
    }
  }

  void _showErpResultDialog(
    Map<String, dynamic> erpItemPayload,
    String message, {
    required String title,
  }) {
    if (!mounted) return;

    Widget detailRow(String label, String value) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
              child: Text(
                label,
                style: TextStyle(
                  color: context.bp.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              child: Text(
                value.isEmpty ? '-' : value,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      );
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.check_circle, color: context.bp.ok),
            const SizedBox(width: 8),
            Expanded(child: Text(title)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.isNotEmpty) ...[
              Text(message),
              const SizedBox(height: 16),
            ],
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.bp.bg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: context.bp.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  detailRow(
                    'material_code',
                    erpItemPayload['material_code']?.toString() ?? '',
                  ),
                  detailRow(
                    'vendor_id',
                    erpItemPayload['vendor_id']?.toString() ?? '',
                  ),
                  detailRow(
                    'vendor_sequence',
                    erpItemPayload['vendor_sequence']?.toString() ?? '',
                  ),
                  detailRow(
                    'vendor_name',
                    erpItemPayload['vendor_name']?.toString() ?? '',
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('ปิด'),
          ),
        ],
      ),
    );
  }

  void _showApprovalDialog(ProductQuotation product) {
    String generateMaterialCode() {
      const prefix = 'MAT';
      return '$prefix-${product.quotationId.toString().padLeft(5, '0')}';
    }

    final materialCode = generateMaterialCode();
    // ยังไม่ใช้ตอนนี้ เก็บไว้เปิดใช้รอบถัดไป
    // final matTypeIdController = TextEditingController();
    // final countUnitIdController = TextEditingController();
    // final indTypeIdController = TextEditingController();
    // final warehouseIdController = TextEditingController();
    // final sectorTypeIdController = TextEditingController();
    final vendorIdController = TextEditingController();
    final vendorSequenceController = TextEditingController();
    final vendorNameController = TextEditingController();
    final commentController = TextEditingController();
    // final unitPriceController = TextEditingController(
    //   text: product.starPrice?.toString() ?? '',
    // );
    // final currencyCodeController = TextEditingController(text: 'THB');
    // final qtyPerUnitController = TextEditingController(text: '1');
    bool sendToErp = false;

    Map<String, dynamic> buildErpItemPayload() {
      // int? parseIntController(TextEditingController c) =>
      //     int.tryParse(c.text.trim());
      // double? parseDoubleController(TextEditingController c) =>
      //     double.tryParse(c.text.trim());

      final payload = <String, dynamic>{
        'material_code': materialCode,
        'material_name': product.description ?? '',
        'vendor_id': vendorIdController.text.trim(),
        'vendor_sequence': vendorSequenceController.text.trim(),
        'vendor_name': vendorNameController.text.trim(),
        'unit_price': product.starPrice,
        'currency_code': 'THB',
        'image_urls': product.imageUrls,
        'material_type': 'material',
        'created_by': _adminUserId,
        'updated_by': _adminUserId,
        'qty_per_unit': 1,
        // ยังไม่ใช้ตอนนี้ เก็บไว้เปิดใช้รอบถัดไป
        // 'mat_type_id': parseIntController(matTypeIdController),
        // 'count_unit_id': parseIntController(countUnitIdController),
        // 'ind_type_id': parseIntController(indTypeIdController),
        // 'warehouse_id': parseIntController(warehouseIdController),
        // 'sector_type_id': parseIntController(sectorTypeIdController),
      };

      payload.removeWhere((key, value) {
        if (value == null) return true;
        if (value is String && value.isEmpty) return true;
        if (value is List && value.isEmpty) return true;
        return false;
      });

      return payload;
    }

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocalState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420, maxHeight: 700),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'อนุมัติสินค้า',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.bp.bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: context.bp.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ชื่อสินค้า: ${product.description ?? '-'}'),
                        const SizedBox(height: 6),
                        Text(
                            'เบอร์โทร: ${SellerPhoneResolver.display(product, _resolvedPhones)}'),
                        const SizedBox(height: 6),
                        Text('ราคาเริ่มต้น: ${product.formattedPrice}'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: commentController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'ข้อความถึงผู้ลงสินค้า (ไม่บังคับ)',
                      helperText: 'เว้นว่างไว้ระบบจะส่งข้อความแจ้งผลมาตรฐานให้',
                      helperMaxLines: 2,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: context.bp.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: context.bp.primarySoft),
                    ),
                    child: SwitchListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                      title: const Text('ส่งเข้า ERP ด้วย'),
                      subtitle: const Text('ส่งเข้ารายการรออนุมัติใน ERP'),
                      value: sendToErp,
                      onChanged: (value) {
                        setLocalState(() {
                          sendToErp = value;
                        });
                      },
                    ),
                  ),
                  if (sendToErp) ...[
                    const SizedBox(height: 12),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: context.bp.primarySoft,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: context.bp.primarySoft),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'ข้อมูล Vendor',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: context.bp.primary,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'material_code จะถูกสร้างอัตโนมัติและแสดงหลังบันทึกสำเร็จ',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: context.bp.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: vendorIdController,
                              decoration: const InputDecoration(
                                labelText: 'รหัสผู้ขายใน ERP (vendor_id) *',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: vendorSequenceController,
                              decoration: const InputDecoration(
                                labelText: 'ลำดับผู้ขาย (vendor_sequence)',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: vendorNameController,
                              decoration: const InputDecoration(
                                labelText: 'ชื่อผู้ขายใน ERP (vendor_name) *',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('ยกเลิก'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            final comment = commentController.text;
                            Navigator.pop(context);
                            _approveProduct(
                              product,
                              'rejected',
                              comment: comment,
                            );
                          },
                          style: OutlinedButton.styleFrom(foregroundColor: context.bp.bad),
                          child: const Text('ปฏิเสธ'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: sendToErp
                          ? () {
                              final payload = buildErpItemPayload();
                              if ((payload['vendor_id']?.toString().trim().isEmpty ?? true) ||
                                  (payload['vendor_name']?.toString().trim().isEmpty ?? true)) {
                                _showErrorSnackBar(
                                  'กรุณากรอกรหัสและชื่อผู้ขายใน ERP',
                                );
                                return;
                              }
                              Navigator.pop(context);
                              _submitToErpOnly(payload);
                            }
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.bp.primary,
                        foregroundColor: context.bp.onStrong,
                      ),
                      child: const Text('ส่ง ERP อย่างเดียว'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        if (sendToErp) {
                          final payload = buildErpItemPayload();
                          if ((payload['vendor_id']?.toString().trim().isEmpty ?? true) ||
                              (payload['vendor_name']?.toString().trim().isEmpty ?? true)) {
                            _showErrorSnackBar(
                              'กรุณากรอกรหัสและชื่อผู้ขายใน ERP',
                            );
                            return;
                          }
                        }
                        final payload =
                            sendToErp ? buildErpItemPayload() : null;
                        final comment = commentController.text;
                        Navigator.pop(context);
                        _approveProduct(
                          product,
                          'approved',
                          sendToErp: sendToErp,
                          erpItemPayload: payload,
                          comment: comment,
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.bp.ok,
                        foregroundColor: context.bp.onStrong,
                      ),
                      child: const Text('อนุมัติ'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
