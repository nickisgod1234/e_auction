import 'package:e_auction/views/first_page/add_auction_page/widget_add/delivery_section.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/add_auction_page/widget_add/bulk_sale_section.dart';
import 'package:e_auction/views/first_page/add_auction_page/widget_add/price_section.dart';
import 'package:e_auction/views/first_page/add_auction_page/widget_add/date_section.dart';
import 'package:e_auction/views/first_page/add_auction_page/widget_add/image_section.dart';
import 'package:flutter/material.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'widget_add/add_auction_widgets.dart';
import 'widget_add/add_auction_methods.dart';
import 'widget_add/add_auction_state.dart';
import 'promotion_policy_page.dart';
import 'package:intl/intl.dart';
import 'package:e_auction/services/product_status_notifier.dart';
import 'package:e_auction/utils/format.dart';
import 'package:e_auction/views/first_page/widgets/image_cache_size.dart';
import 'package:e_auction/views/first_page/widgets/complete_profile_dialog.dart';

part 'add_auction/relist_dialog.dart';
part 'add_auction/relist_loader.dart';

/// หน้าลงขายสินค้าประมูล
///
/// [embedded] = แสดงเป็นแท็บในหน้าแรก (แตะ "ลงขาย" บนแถบล่าง) แถบล่างยังอยู่ จึงไม่มีปุ่มย้อนกลับ
/// ลงขายสำเร็จแล้วเรียก [onSubmitted] (หน้าแรกพาไปแท็บ "ของฉัน" และโหลดรายการใหม่) แทนการปิดหน้า
class AddAuctionPage extends StatefulWidget {
  const AddAuctionPage({super.key, this.embedded = false, this.onSubmitted});

  final bool embedded;
  final VoidCallback? onSubmitted;

  @override
  State<AddAuctionPage> createState() => _AddAuctionPageState();
}

class _AddAuctionPageState extends State<AddAuctionPage> {
  late AddAuctionState _state;

  /// ให้ส่วนที่แยกไป part file (extension) สั่งวาดใหม่ได้ (setState ใช้ได้เฉพาะในคลาส)
  void _update(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    _state = AddAuctionState();
    _state.initializeDefaults();
    _loadQuotationTypes();
  }

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  Future<void> _loadQuotationTypes() async {
    _state.updateLoadingQuotationTypes(true);
    setState(() {});

    try {
      final types = await AddAuctionMethods.loadQuotationTypes();
      _state.updateQuotationTypes(types);
    } catch (e) {
      if (!mounted) return;
      // Handle error
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('เกิดข้อผิดพลาดในการโหลดประเภทสินค้า: ${AppError.from(e).message}'),
          backgroundColor: context.bp.bad,
        ),
      );
    } finally {
      _state.updateLoadingQuotationTypes(false);
      if (mounted) setState(() {});
    }
  }

  Future<void> _pickImage() async {
    if (_state.selectedImages.length >= 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('เพิ่มรูปภาพได้สูงสุด 5 รูป'),
          backgroundColor: context.bp.warn,
        ),
      );
      return;
    }
    final image = await AddAuctionMethods.pickImage();
    if (!mounted) return;
    if (image != null) {
      _state.addSelectedImage(image);
      setState(() {});
    }
  }

  Future<void> _takePhoto() async {
    if (_state.selectedImages.length >= 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('เพิ่มรูปภาพได้สูงสุด 5 รูป'),
          backgroundColor: context.bp.warn,
        ),
      );
      return;
    }
    final image = await AddAuctionMethods.takePhoto();
    if (!mounted) return;
    if (image != null) {
      _state.addSelectedImage(image);
      setState(() {});
    }
  }
  
  void _removeImage(int index) {
    _state.removeSelectedImage(index);
    setState(() {});
  }

  Future<void> _selectDate(BuildContext context, bool isStartDate) async {
    final date = await AddAuctionMethods.selectDate(context, isStartDate);
    if (!mounted) return;
    if (date != null) {
      if (isStartDate) {
        _state.updateStartDate(date);
      } else {
        _state.updateEndDate(date);
      }
      setState(() {});
    }
  }

  void _updatePercentageMode(bool isPercentage) {
    _state.updatePercentageMode(isPercentage);
    setState(() {});
  }

  void _updatePercentageValue(double value) {
    _state.updatePercentageValue(value);
    setState(() {});
  }

  void _updateQuotationType(String? id, String? name) {
    // Find the selected type to get the code
    String? typeCode;
    if (id != null) {
      final selectedType = _state.quotationTypes.firstWhere(
        (type) => type['id'].toString() == id,
        orElse: () => {'code': ''},
      );
      typeCode = selectedType['code']?.toString();
    }

    _state.updateSelectedQuotationType(id, name, typeCode);
    setState(() {});
  }

  void _showImageSelectionDialog() {
    showModalBottomSheet(
      context: context,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext context) {
        return Container(
          padding: EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'เลือกรูปภาพสินค้า',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _pickImage();
                      },
                      icon: Icon(Icons.photo_library),
                      label: Text('เลือกรูปจากแกลเลอรี่'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.bp.primary,
                        foregroundColor: context.bp.onPrimary,
                        padding: EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _takePhoto();
                      },
                      icon: Icon(Icons.camera_alt),
                      label: Text('ถ่ายรูปใหม่'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.bp.ok,
                        foregroundColor: context.bp.isDark ? context.bp.bg : context.bp.surface,
                        padding: EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                child: Text('ยกเลิก'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _submitForm() async {
    // ตรวจสอบว่ามีรูปภาพหรือไม่
    if (_state.selectedImages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('กรุณาเลือกรูปภาพสินค้าอย่างน้อย 1 รูปก่อนเพิ่มประมูล'),
          backgroundColor: context.bp.bad,
          action: SnackBarAction(
            label: 'เลือกรูป',
            onPressed: () {
              _showImageSelectionDialog();
            },
          ),
        ),
      );
      return;
    }

    if (!_state.validateForm()) {
      return;
    }

    // Validate using service
    final validation = _state.validateAuctionData();
    if (!validation['isValid']) {
      final errors = validation['errors'] as Map<String, String>;
      final errorMessage = errors.values.join('\n');
      AddAuctionMethods.showErrorDialog(context, errorMessage);
      return;
    }

    final confirmed = await AddAuctionMethods.showConfirmationDialog(context);
    if (!mounted) return;
    if (!confirmed) {
      return;
    }

    _state.updateSubmittingState(true);
    setState(() {});

    try {
      final auctionData = await _state.getFormattedAuctionData();
      final result = await AddAuctionMethods.saveAuction(
        auctionData: auctionData,
        imageFiles: _state.selectedImages,
      );

      if (result['status'] == 'success') {
        // ให้ตัวเฝ้าดูรู้จักสินค้าใหม่ทันที จะได้แจ้งเตือนเมื่อ admin พิจารณาเสร็จ
        await ProductStatusNotifier.discoverPendingProducts(force: true);
        if (!mounted) return;

        AddAuctionMethods.showSuccessDialog(context, onDone: widget.onSubmitted);
        _state.resetForm();
      } else {
        if (!mounted) return;
        AddAuctionMethods.showErrorDialog(
            context, result['message'] ?? 'เกิดข้อผิดพลาด');
      }
    } on AppError catch (e) {
      if (!mounted) return;
      // ทาง cm-api: ยังไม่มีชื่อ (403 PROFILE_INCOMPLETE) → กรอกชื่อแล้วส่งใหม่อีกครั้ง
      if (e.code == 'PROFILE_INCOMPLETE') {
        _state.updateSubmittingState(false);
        setState(() {});
        if (await showCompleteProfileDialog(context, action: 'ลงขาย') && mounted) {
          await _submitAgainAfterProfile();
        }
        return;
      }
      AddAuctionMethods.showErrorDialog(context, 'เกิดข้อผิดพลาด: ${e.message}');
    } catch (e) {
      if (!mounted) return;
      AddAuctionMethods.showErrorDialog(context, 'เกิดข้อผิดพลาด: ${AppError.from(e).message}');
    } finally {
      _state.updateSubmittingState(false);
      if (mounted) setState(() {});
    }
  }

  /// ส่งสินค้าเดิมอีกครั้งหลังกรอกชื่อ (ไม่ถามยืนยันซ้ำ)
  Future<void> _submitAgainAfterProfile() async {
    _state.updateSubmittingState(true);
    setState(() {});
    try {
      final result = await AddAuctionMethods.saveAuction(
        auctionData: await _state.getFormattedAuctionData(),
        imageFiles: _state.selectedImages,
      );
      if (!mounted) return;
      if (result['status'] == 'success') {
        AddAuctionMethods.showSuccessDialog(context, onDone: widget.onSubmitted);
        _state.resetForm();
      } else {
        AddAuctionMethods.showErrorDialog(context, result['message'] ?? 'เกิดข้อผิดพลาด');
      }
    } catch (e) {
      if (mounted) AddAuctionMethods.showErrorDialog(context, 'เกิดข้อผิดพลาด: ${AppError.from(e).message}');
    } finally {
      _state.updateSubmittingState(false);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('เพิ่มประมูล'),
        elevation: 0,
        automaticallyImplyLeading: !widget.embedded,
        actions: [
          // ปุ่มมีป้ายบอก (เดิมเป็นไอคอนเขียวไม่มีชื่อ ผู้ใช้ไม่รู้ว่ากดแล้วได้อะไร)
          Tooltip(
            message: 'ลงซ้ำจากสินค้าเก่า',
            child: TextButton.icon(
              onPressed: _showRelistDialog,
              style: TextButton.styleFrom(foregroundColor: context.bp.onHeader),
              icon: const Icon(Icons.repeat, size: 20),
              label: const Text('ลงซ้ำ'),
            ),
          ),
        ],
      ),
      body: Form(
        key: _state.formKey,
        child: SingleChildScrollView(
          child: Column(
            children: [
              // Relist Button Banner
              // Container(
              //   margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              //   child: ElevatedButton.icon(
              //     onPressed: _showRelistDialog,
              //     icon: Icon(Icons.repeat, color: Colors.white),
              //     label: Text(
              //       'ลงซ้ำจากสินค้าเก่า',
              //       style: TextStyle(
              //         fontSize: 16,
              //         fontWeight: FontWeight.bold,
              //         color: Colors.white,
              //       ),
              //     ),
              //     style: ElevatedButton.styleFrom(
              //       backgroundColor: context.bp.ok,
              //       padding: const EdgeInsets.symmetric(vertical: 16),
              //       shape: RoundedRectangleBorder(
              //         borderRadius: BorderRadius.circular(12),
              //       ),
              //       elevation: 2,
              //     ),
              //   ),
              // ),

              // Promotion Banner (พื้นอ่อนสีเตือนของธีม ตัวอักษรสีข้อความ อ่านออกทุกธีม)
              Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: context.bp.warnBg,
                  borderRadius: BorderRadius.circular(context.bp.radius),
                  border: Border.all(color: context.bp.warn.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.local_offer,
                      color: context.bp.warn,
                      size: 32,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'โปรโมชั่นพิเศษ!',
                            style: TextStyle(
                              color: context.bp.warn,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'ค่าธรรมเนียมเพียง 2% จากยอดชนะ',
                            style: TextStyle(
                              color: context.bp.text,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const PromotionPolicyPage(),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        elevation: 0,
                      ),
                      child: const Text(
                        'ดูรายละเอียด',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Image Section
              AuctionImageSection.build(
                selectedImages: _state.selectedImages,
                onPickImage: _pickImage,
                onTakePhoto: _takePhoto,
                onRemoveImage: _removeImage,
              ),

              // Quotation Type Dropdown
              AddAuctionWidgets.buildQuotationTypeDropdown(
                quotationTypes: _state.quotationTypes,
                isLoadingQuotationTypes: _state.isLoadingQuotationTypes,
                selectedQuotationTypeId: _state.selectedQuotationTypeId,
                selectedQuotationTypeName: _state.selectedQuotationTypeName,
                onQuotationTypeChanged: _updateQuotationType,
              ),
              // Product Info Section
              AddAuctionWidgets.buildTextField(
                label: 'ชื่อสินค้า *',
                controller: _state.productNameController,
                validator: (value) =>
                    AddAuctionMethods.validateRequired(value, 'ชื่อสินค้า'),
              ),

              // Date Section
              AuctionDateSection.build(
                startDate: _state.startDate,
                endDate: _state.endDate,
                onSelectStartDate: () => _selectDate(context, true),
                onSelectEndDate: () => _selectDate(context, false),
              ),
              AddAuctionWidgets.buildTextField(
                label: 'รายละเอียดสินค้า *',
                controller: _state.descriptionController,
                maxLines: 3,
                validator: (value) => AddAuctionMethods.validateRequired(
                    value, 'รายละเอียดสินค้า'),
              ),
              AddAuctionWidgets.buildTextField(
                label: 'หมายเหตุ (ถ้ามี)',
                controller: _state.notesController,
                maxLines: 2,
                validator: (value) => null, // Optional
              ),

              // Delivery Section
              AuctionDeliverySection.build(
                deliveryType: _state.deliveryType,
                deliveryPriceController: _state.deliveryPriceController,
                deliveryPricePerKmController: _state.deliveryPricePerKmController,
                onDeliveryTypeChanged: (value) {
                  _state.deliveryType = value;
                  setState(() {});
                },
                onDeliveryPriceChanged: (value) {
                  setState(() {});
                },
                onDeliveryPricePerKmChanged: (value) {
                  setState(() {});
                },
              ),

              // Bulk Sale Section for AS03
              if (_state.selectedQuotationTypeCode == 'AS03')
                AuctionBulkSaleSection.build(
                  startingPriceController: _state.startingPriceController,
                  maxQuantityController: _state.maxQuantityController,
                  onStartingPriceChanged: (value) {
                    setState(() {});
                  },
                ),

              // Combined Price Section (for non-AS03 types)
              if (_state.selectedQuotationTypeCode != 'AS03')
                AuctionPriceSection.build(
                  startingPriceController: _state.startingPriceController,
                  minIncrementController: _state.minIncrementController,
                  isPercentage: _state.isPercentage,
                  percentageValue: _state.percentageValue,
                  currentPrice: _state.getCurrentPrice(),
                  hasStartingPrice: _state.getCurrentPrice() > 0,
                  onStartingPriceChanged: (value) {
                    // อัปเดตราคาปัจจุบันเมื่อราคาเริ่มต้นเปลี่ยน
                    final currentPrice = _state.getCurrentPrice();
                    final minIncrement = _state.getMinIncrement();

                    // ถ้าขั้นต่ำการเพิ่มเกินราคาปัจจุบัน ให้ reset เป็น 0
                    if (minIncrement > currentPrice && currentPrice > 0) {
                      _state.minIncrementController.clear();
                    }

                    setState(() {});
                  },
                  onMinIncrementChanged: (value) {
                    // อัปเดตขั้นต่ำการเพิ่มเมื่อจำนวนเงินคงที่เปลี่ยน
                    setState(() {});
                  },
                  onPercentageChanged: _updatePercentageMode,
                  onPercentageValueChanged: _updatePercentageValue,
                  // เพิ่ม parameters สำหรับการคำนวณราคา
                  costPriceController: _state.costPriceController,
                  quantityController: _state.quantityController,
                  onCostPriceChanged: (value) {
                    setState(() {});
                  },
                  onQuantityChanged: (value) {
                    setState(() {});
                  },
                  context: context,
                  showCostCalculation: _state.showCostCalculation,
                  onShowCostCalculationChanged: (show) {
                    _state.updateShowCostCalculation(show);
                    setState(() {});
                  },
                ),

              // Bidder Count Section
              // AddAuctionWidgets.buildBidderCountSection(
              //   bidderCount: 0,
              //   onBidderCountChanged: (value) {}, // ไม่ใช้ callback
              // ),

              // Seller Info Section
              // AddAuctionWidgets.buildSellerInfoSection(
              //   sellerNameController: _state.sellerNameController,
              //   sellerPhoneController: _state.sellerPhoneController,
              // ),

              // Submit Button
              Container(
                margin: const EdgeInsets.all(16),
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: (_state.isSubmitting || _state.selectedImages.isEmpty) ? null : _submitForm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.bp.primary,
                    foregroundColor: context.bp.onPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _state.isSubmitting
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: context.bp.muted,
                              ),
                            ),
                            SizedBox(width: 8),
                            Text('กำลังเพิ่มประมูล...'),
                          ],
                        )
                      : Text(
                          _state.selectedImages.isEmpty ? 'กรุณาเลือกรูปภาพก่อน' : 'เพิ่มประมูล',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}
