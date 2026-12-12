import 'package:flutter/material.dart';
import 'package:e_auction/core/app_log.dart';
import 'dart:io';
import 'package:e_auction/services/add_auction_service/add_auction_service.dart';
import 'package:intl/intl.dart';

class AddAuctionState {
  // Form Controllers
  final TextEditingController productNameController = TextEditingController();
  final TextEditingController descriptionController = TextEditingController();
  final TextEditingController notesController = TextEditingController();
  final TextEditingController startingPriceController = TextEditingController();
  final TextEditingController minIncrementController = TextEditingController();
  
  // Cost Calculation Controllers
  final TextEditingController costPriceController = TextEditingController();
  final TextEditingController quantityController = TextEditingController();
  bool showCostCalculation = false;

  
  // Form Key
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  
  // State Variables
  DateTime? startDate;
  DateTime? endDate;
  List<File> selectedImages = []; // Changed to support up to 5 images
  bool isPercentage = false;
  double percentageValue = 3.0; // Default 3%
  
  // Quotation Types
  List<Map<String, dynamic>> quotationTypes = [];
  String? selectedQuotationTypeId;
  String? selectedQuotationTypeName;
  String? selectedQuotationTypeCode;
  bool isLoadingQuotationTypes = false;
  
  // Loading State
  bool isSubmitting = false;
  
  // Quantity fields for AS03
  final TextEditingController maxQuantityController = TextEditingController();
  final TextEditingController currentQuantityController = TextEditingController();
  
  // Flag to indicate if data is loaded from previous auction
  bool isRelistingFromPrevious = false;
  
  // Delivery/Delivery options
  String? deliveryType; // 'free', 'fixed', 'distance'
  final TextEditingController deliveryPriceController = TextEditingController();
  final TextEditingController deliveryDistanceController = TextEditingController();
  final TextEditingController deliveryPricePerKmController = TextEditingController();
  
  // Initialize default values
  void initializeDefaults() {
    startingPriceController.text = '0';
    minIncrementController.text = '0';
    costPriceController.text = '';
    quantityController.text = '';
    isRelistingFromPrevious = false;
    deliveryType = null;
    deliveryPriceController.clear();
    deliveryDistanceController.clear();
    deliveryPricePerKmController.clear();
  }
  
  // Dispose all controllers
  void dispose() {
    productNameController.dispose();
    descriptionController.dispose();
    notesController.dispose();
    startingPriceController.dispose();
    minIncrementController.dispose();
    costPriceController.dispose();
    quantityController.dispose();
    maxQuantityController.dispose();
    currentQuantityController.dispose();
    deliveryPriceController.dispose();
    deliveryDistanceController.dispose();
    deliveryPricePerKmController.dispose();
    // ลบการ dispose seller controllers ออกเพราะไม่ใช้แล้ว
  }
  
  // Update selected images
  void addSelectedImage(File image) {
    if (selectedImages.length < 5) {
      selectedImages.add(image);
    }
  }
  
  void removeSelectedImage(int index) {
    if (index >= 0 && index < selectedImages.length) {
      selectedImages.removeAt(index);
    }
  }
  
  void clearSelectedImages() {
    selectedImages.clear();
  }
  
  // Update start date
  void updateStartDate(DateTime? date) {
    startDate = date;
  }
  
  // Update end date
  void updateEndDate(DateTime? date) {
    endDate = date;
  }
  
  // Update percentage mode
  void updatePercentageMode(bool isPercentage) {
    this.isPercentage = isPercentage;
  }
  
  // Update percentage value
  void updatePercentageValue(double value) {
    percentageValue = value;
  }
  
  // Update show cost calculation
  void updateShowCostCalculation(bool show) {
    showCostCalculation = show;
  }

  
  // Update quotation types
  void updateQuotationTypes(List<Map<String, dynamic>> types) {
    quotationTypes = types;
  }
  
  // Update selected quotation type
  void updateSelectedQuotationType(String? id, String? name, String? code) {
    selectedQuotationTypeId = id;
    selectedQuotationTypeName = name;
    selectedQuotationTypeCode = code;
  }
  
  // Update loading state for quotation types
  void updateLoadingQuotationTypes(bool loading) {
    isLoadingQuotationTypes = loading;
  }
  
  // Update submitting state
  void updateSubmittingState(bool submitting) {
    isSubmitting = submitting;
  }
  
  // Get current price
  double getCurrentPrice() {
    try {
      // Parse directly (no formatting)
      return double.parse(startingPriceController.text);
    } catch (e) {
      return 0.0;
    }
  }
  
  // Get min increment
  double getMinIncrement() {
    if (isPercentage) {
      return getCurrentPrice() * percentageValue / 100;
    }
    try {
      // Parse directly (no formatting)
      if (minIncrementController.text.isEmpty) {
        return 0.0;
      }
      return double.parse(minIncrementController.text);
    } catch (e) {
      return 0.0;
    }
  }
  
  // Validate form
  bool validateForm() {
    return formKey.currentState?.validate() ?? false;
  }

  // Validate auction data using service
  Map<String, dynamic> validateAuctionData() {
    return AddAuctionService.validateAuctionData(getAuctionData());
  }
  
  // Build delivery info string
  String _buildDeliveryInfo() {
    if (deliveryType == null) return '';
    
    String deliveryInfo = '';
    switch (deliveryType) {
      case 'free':
        deliveryInfo = 'จัดส่งฟรี';
        break;
      case 'fixed':
        final price = deliveryPriceController.text.trim();
        if (price.isNotEmpty) {
          deliveryInfo = 'ส่งราคาเหมา: ฿${price}';
        }
        break;
      case 'distance':
        final pricePerKm = deliveryPricePerKmController.text.trim();
        if (pricePerKm.isNotEmpty) {
          deliveryInfo = 'ส่งตามระยะทาง: ฿$pricePerKm ต่อ กม.';
        }
        break;
    }
    return deliveryInfo;
  }

  // Get combined notes with delivery info
  String getCombinedNotes() {
    final notes = notesController.text.trim();
    final deliveryInfo = _buildDeliveryInfo();
    
    if (notes.isEmpty && deliveryInfo.isEmpty) {
      return '';
    } else if (notes.isEmpty) {
      return deliveryInfo;
    } else if (deliveryInfo.isEmpty) {
      return notes;
    } else {
      return '$notes | $deliveryInfo';
    }
  }

  // Get auction data for API
  Map<String, dynamic> getAuctionData() {
    final data = {
      'product_name': productNameController.text,
      'description': descriptionController.text,
      'notes': getCombinedNotes(), // Combine notes with delivery info
      'starting_price': getCurrentPrice(),
      'min_increment': selectedQuotationTypeCode == 'AS03' ? 0 : getMinIncrement(), // AS03 doesn't need min_increment
      // ส่งทั้งวันและเวลาที่ผู้ขายเลือก (เดิมส่งแค่วันที่ เวลาถูกทิ้ง ⚠1 · ERP อ่านด้วย strtotime)
      'start_date': startDate != null ? DateFormat('yyyy-MM-dd HH:mm:ss').format(startDate!) : '',
      'end_date': endDate != null ? DateFormat('yyyy-MM-dd HH:mm:ss').format(endDate!) : '',
      'purchase_order_type_id': selectedQuotationTypeId,
      'quotation_type_code': selectedQuotationTypeCode, // Add type code for validation
      // ลบ seller_name และ seller_phone ออกเพราะไม่ใช้แล้ว
    };
    
    // Add quantity data for AS03 (use max_quantity_available for API)
    if (selectedQuotationTypeCode == 'AS03') {
      // max_quantity_available = จำนวนสินค้าทั้งหมด (maxQuantityController)
      final maxQty = maxQuantityController.text.isNotEmpty 
          ? int.tryParse(maxQuantityController.text.trim()) ?? 0 
          : 0;
      data['max_quantity_available'] = maxQty;
      AppLog.d('DEBUG: getAuctionData - AS03 detected, max_quantity_available set to: $maxQty (from maxQuantityController: "${maxQuantityController.text}")');
    } else {
      AppLog.d('DEBUG: getAuctionData - Not AS03, selectedQuotationTypeCode: $selectedQuotationTypeCode');
    }
    
    // Debug: Print the raw auction data
    AppLog.d('DEBUG: Raw auction data from form:');
    AppLog.d('Product Name: ${data['product_name']}');
    AppLog.d('Description: ${data['description']}');
    AppLog.d('Notes: ${data['notes']}');
    AppLog.d('Starting Price: ${data['starting_price']}');
    AppLog.d('Min Increment: ${data['min_increment']}');
    AppLog.d('Start Date: ${data['start_date']}');
    AppLog.d('End Date: ${data['end_date']}');
    AppLog.d('Purchase Order Type ID: ${data['purchase_order_type_id']}');
    if (selectedQuotationTypeCode == 'AS03') {
      AppLog.d('Max Quantity Available: ${data['max_quantity_available']}');
    }
    // ลบ debug prints สำหรับ seller info
    
    return data;
  }

  // Get formatted auction data for API using service
  Future<Map<String, dynamic>> getFormattedAuctionData() async {
    return await AddAuctionService.formatAuctionDataForAPI(getAuctionData());
  }
  
  // Reset form
  void resetForm() {
    productNameController.clear();
    descriptionController.clear();
    notesController.clear();
    startingPriceController.text = '0';
    minIncrementController.text = '100';
    maxQuantityController.clear();
    currentQuantityController.clear();
    deliveryType = null;
    deliveryPriceController.clear();
    deliveryDistanceController.clear();
    deliveryPricePerKmController.clear();
    // ลบการ clear seller controllers ออกเพราะไม่ใช้แล้ว
    
    startDate = null;
    endDate = null;
    selectedImages.clear();
    isPercentage = false;
    percentageValue = 3.0;
    selectedQuotationTypeId = null;
    selectedQuotationTypeName = null;
    selectedQuotationTypeCode = null;
    isSubmitting = false;
  }
  
  // Check if form is complete
  bool isFormComplete() {
    bool basicComplete = productNameController.text.isNotEmpty &&
           descriptionController.text.isNotEmpty &&
           startingPriceController.text.isNotEmpty &&
           // ลบการตรวจสอบ seller fields ออกเพราะไม่ใช้แล้ว
           startDate != null &&
           endDate != null &&
           selectedQuotationTypeId != null;
    
    // Additional validation for AS03
    if (selectedQuotationTypeCode == 'AS03') {
      return basicComplete &&
             maxQuantityController.text.isNotEmpty;
    }
    
    return basicComplete;
  }
} 