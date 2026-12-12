import 'package:flutter/material.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:e_auction/services/approval_chat_notifier.dart';
import 'package:e_auction/services/product_approval_service.dart';
import 'package:e_auction/services/seller_phone_resolver.dart';
import 'package:e_auction/views/first_page/admin_dashboard/product_detail_modal.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:e_auction/views/first_page/widgets/image_cache_size.dart';

part 'product_approval/image_gallery_dialog.dart';
part 'product_approval/approval_flow.dart';

class ProductApprovalPage extends StatefulWidget {
  const ProductApprovalPage({super.key});

  @override
  State<ProductApprovalPage> createState() => _ProductApprovalPageState();
}

class _ProductApprovalPageState extends State<ProductApprovalPage> {
  List<ProductQuotation> _products = [];
  bool _isLoading = false;
  String _selectedStatus = '';
  String _selectedType = '';
  String? _selectedDate;
  // ignore: unused_field
  int _adminUserId = 1;
  // เบอร์ที่เติมจากฐานข้อมูลแอป สำหรับรายการที่ ERP ไม่ส่งเบอร์มา
  Map<int, String> _resolvedPhones = {};
  late ProductApprovalService _productApprovalService;
  late ApprovalChatNotifier _approvalChatNotifier;
  late SellerPhoneResolver _sellerPhoneResolver;

  @override
  void initState() {
    super.initState();
    _productApprovalService = ProductApprovalService.defaultInstance();
    _approvalChatNotifier = ApprovalChatNotifier(
      approvalService: _productApprovalService,
    );
    _sellerPhoneResolver = SellerPhoneResolver(
      approvalService: _productApprovalService,
    );
    _loadAdminUserId();
    _loadProducts();
  }

  Future<void> _loadAdminUserId() async {
    final prefs = await SharedPreferences.getInstance();
    final idString = prefs.getString('id') ?? '';
    final parsedId = int.tryParse(idString);
    if (parsedId != null && parsedId > 0 && mounted) {
      setState(() {
        _adminUserId = parsedId;
      });
    }
  }

  Future<void> _loadProducts() async {
    setState(() => _isLoading = true);
    
    try {
      final response = await _productApprovalService.getPendingProducts(
        status: _selectedStatus.isEmpty ? null : _selectedStatus,
        type: _selectedType.isEmpty ? null : _selectedType,
        date: _selectedDate,
      );
      if (!mounted) return;
      
      if (response.status == 'success') {
        setState(() {
          _products = response.data;
        });
        _fillMissingPhones(response.data);
      } else {
        _showErrorSnackBar(response.message);
      }
    } catch (e) {
      if (!mounted) return;
      _showErrorSnackBar('เกิดข้อผิดพลาดในการโหลดข้อมูล: ${AppError.from(e).message}');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// เติมเบอร์ทีหลังแบบไม่บล็อกการแสดงรายการ เพราะต้องยิงเพิ่มหลาย request
  Future<void> _fillMissingPhones(List<ProductQuotation> products) async {
    final resolved = await _sellerPhoneResolver.resolveMissing(products);
    if (!mounted || resolved.isEmpty) return;

    setState(() {
      _resolvedPhones = {..._resolvedPhones, ...resolved};
    });
  }

  void _showProductDetail(ProductQuotation product) async {
    try {
      final response = await _productApprovalService.getProductDetail(product.quotationId);
      if (!mounted) return;
      if (response.status == 'success' && response.data.isNotEmpty) {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (context) => ProductDetailModal(
            product: response.data.first,
            resolvedPhone: _resolvedPhones[product.quotationId],
            // ส่งผลจริงไปเซิร์ฟเวอร์ (ทางเดียวกับปุ่มในรายการ) แล้วโหลดรายการใหม่
            onDecision: (status, comment) =>
                _approveProduct(response.data.first, status, comment: comment),
          ),
        );
      } else {
        _showErrorSnackBar('ไม่สามารถโหลดรายละเอียดสินค้าได้');
      }
    } catch (e) {
      _showErrorSnackBar('เกิดข้อผิดพลาดในการโหลดรายละเอียด: ${AppError.from(e).message}');
    }
  }

  void _showSuccessSnackBar(String message) {
    // แอดมินอาจออกจากหน้าไปแล้วระหว่างรอเซิร์ฟเวอร์
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: context.bp.ok,
      ),
    );
  }

  void _showErrorSnackBar(String message) {
    // แอดมินอาจออกจากหน้าไปแล้วระหว่างรอเซิร์ฟเวอร์
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: context.bp.bad,
      ),
    );
  }

  Widget _buildProductImage(ProductQuotation product, int productIndex) {
    final imageUrls = product.imageUrls;
    
    if (imageUrls.isEmpty) {
      return Container(
        width: double.infinity,
        height: double.infinity,
        color: context.bp.surfaceAlt,
        child: Icon(
          Icons.image_not_supported,
          color: context.bp.faint,
          size: 30,
        ),
      );
    }
    
    final imageUrl = imageUrls.first;
    
    return GestureDetector(
      onTap: () => _showImageDialog(imageUrls, 0),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CachedNetworkImage(

            imageUrl: imageUrl,
            memCacheWidth: imageCacheWidth(),
            width: double.infinity,
            height: double.infinity,
            fit: BoxFit.cover,
            placeholder: (context, url) => Container(
              width: double.infinity,
              height: double.infinity,
              color: context.bp.surfaceAlt,
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            errorWidget: (context, url, error) => Container(
              width: double.infinity,
              height: double.infinity,
              color: context.bp.surfaceAlt,
              child: Icon(Icons.image_not_supported, color: context.bp.faint, size: 30),
            ),
            fadeInDuration: const Duration(milliseconds: 200),
          ),
          if (imageUrls.length > 1)
            Positioned(
              top: 2,
              right: 2,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: context.bp.warn,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${imageUrls.length}',
                  style: TextStyle(
                    color: context.bp.onStrong,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showImageDialog(List<String> imageUrls, int initialIndex) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => _ImageGalleryDialog(
        imageUrls: imageUrls,
        initialIndex: initialIndex,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('อนุมัติสินค้า'),
        backgroundColor: context.bp.warn,
      ),
      body: Column(
        children: [
          // Filters
          Container(
            padding: EdgeInsets.all(16),
            color: context.bp.bg,
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _selectedStatus.isEmpty ? null : _selectedStatus,
                        // ให้ข้อความยาวตัดเป็น … แทนล้นช่อง (จอแคบ/ตัวอักษรใหญ่)
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'สถานะ',
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        items: [
                          DropdownMenuItem(value: '', child: Text('ทั้งหมด')),
                          DropdownMenuItem(value: 'pending', child: Text('รออนุมัติ')),
                          DropdownMenuItem(value: 'approved', child: Text('อนุมัติแล้ว')),
                          DropdownMenuItem(value: 'rejected', child: Text('ปฏิเสธ')),
                        ],
                        onChanged: (value) {
                          setState(() {
                            _selectedStatus = value ?? '';
                          });
                        },
                      ),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _selectedType.isEmpty ? null : _selectedType,
                        // ให้ข้อความยาวตัดเป็น … แทนล้นช่อง (จอแคบ/ตัวอักษรใหญ่)
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'ประเภท',
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        items: [
                          DropdownMenuItem(value: '', child: Text('ทั้งหมด')),
                          DropdownMenuItem(value: '3', child: Text('ใบประมูลราคาปกติ')),
                          DropdownMenuItem(value: '4', child: Text('ใบประมูลราคาต่ำสุด')),
                          DropdownMenuItem(value: '5', child: Text('ใบประมูลราคาสูงสุด')),
                        ],
                        onChanged: (value) {
                          setState(() {
                            _selectedType = value ?? '';
                          });
                        },
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        decoration: InputDecoration(
                          labelText: 'วันที่สร้าง',
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        readOnly: true,
                        onTap: () async {
                          final date = await showDatePicker(
                            context: context,
                            initialDate: DateTime.now(),
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now(),
                          );
                          if (date != null) {
                            setState(() {
                              _selectedDate = '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
                            });
                          }
                        },
                        controller: TextEditingController(
                          text: _selectedDate,
                        ),
                      ),
                    ),
                    SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: _loadProducts,
                      child: Text('ค้นหา'),
                      style: ElevatedButton.styleFrom(backgroundColor: context.bp.primary),
                    ),
                    SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _selectedStatus = '';
                          _selectedType = '';
                          _selectedDate = null;
                        });
                        _loadProducts();
                      },
                      child: Text('รีเซ็ต'),
                      style: ElevatedButton.styleFrom(backgroundColor: context.bp.faint),
                    ),
                  ],
                ),
              ],
            ),
          ),
          
          // Products List
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator())
                : _products.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.inbox, size: 64, color: context.bp.muted),
                            SizedBox(height: 16),
                            Text(
                              'ไม่พบข้อมูล',
                              style: TextStyle(fontSize: 18, color: context.bp.muted),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: EdgeInsets.all(16),
                        itemCount: _products.length,
                        itemBuilder: (context, index) {
                          final product = _products[index];
                          return Card(
                            margin: EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      // รูปภาพสินค้า
                                      Container(
                                        width: 60,
                                        height: 60,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: context.bp.line),
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(8),
                                          child: _buildProductImage(product, index),
                                        ),
                                      ),
                                      SizedBox(width: 12),
                                      // ข้อมูลสินค้า
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    product.description ?? 'ไม่ระบุชื่อสินค้า',
                                                    style: TextStyle(
                                                      fontSize: 16,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                    maxLines: 2,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                Container(
                                                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                  decoration: BoxDecoration(
                                                    color: product.statusColor == 'orange' 
                                                        ? context.bp.warnBg 
                                                        : product.statusColor == 'green'
                                                            ? context.bp.okBg
                                                            : context.bp.badBg,
                                                    borderRadius: BorderRadius.circular(12),
                                                  ),
                                                  child: Text(
                                                    product.statusText,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: product.statusColor == 'orange' 
                                                          ? context.bp.warn 
                                                          : product.statusColor == 'green'
                                                              ? context.bp.ok
                                                              : context.bp.bad,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            SizedBox(height: 4),
                                            Row(
                                              children: [
                                                Icon(Icons.phone, size: 14, color: context.bp.muted),
                                                SizedBox(width: 4),
                                                Expanded(
                                                  child: Text(
                                                    SellerPhoneResolver.display(
                                                        product, _resolvedPhones),
                                                    style: TextStyle(fontSize: 12),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            SizedBox(height: 2),
                                            Row(
                                              children: [
                                                Icon(Icons.attach_money, size: 14, color: context.bp.muted),
                                                SizedBox(width: 4),
                                                Expanded(
                                                  child: Text(
                                                    product.formattedPrice,
                                                    style: TextStyle(fontSize: 12),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            SizedBox(height: 2),
                                            Row(
                                              children: [
                                                Icon(Icons.access_time, size: 14, color: context.bp.muted),
                                                SizedBox(width: 4),
                                                Expanded(
                                                  child: Text(
                                                    product.createdAt != null 
                                                        ? '${DateTime.parse(product.createdAt!).day}/${DateTime.parse(product.createdAt!).month} ${DateTime.parse(product.createdAt!).hour.toString().padLeft(2, '0')}:${DateTime.parse(product.createdAt!).minute.toString().padLeft(2, '0')}'
                                                        : '-',
                                                    style: TextStyle(fontSize: 12),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: () => _showProductDetail(product),
                                          icon: Icon(Icons.visibility, size: 16),
                                          label: Text('ดูรายละเอียด'),
                                        ),
                                      ),
                                      if (product.canApprove) ...[
                                        SizedBox(width: 8),
                                        Expanded(
                                          child: ElevatedButton.icon(
                                            onPressed: () => _showApprovalDialog(product),
                                            icon: Icon(Icons.approval, size: 16),
                                            label: Text('อนุมัติ'),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: context.bp.warn,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
