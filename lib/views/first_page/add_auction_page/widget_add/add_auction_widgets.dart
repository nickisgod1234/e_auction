import 'package:flutter/material.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';

// Number Input Formatter for currency
class NumberInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // ถ้า text ว่างเปล่า ให้ return ค่าว่าง
    if (newValue.text.isEmpty) {
      return newValue;
    }
    
    // ถ้า text สั้นกว่าเดิม แสดงว่ากำลังลบ ให้ return ค่าเดิม
    if (newValue.text.length < oldValue.text.length) {
      return newValue;
    }
    
    // Remove all non-digit characters except ฿
    String numericText = newValue.text.replaceAll(RegExp(r'[^\d฿]'), '');
    
    if (numericText.isEmpty) {
      return newValue.copyWith(text: '');
    }
    
    // Remove ฿ symbol for parsing
    String cleanNumericText = numericText.replaceAll('฿', '');
    
    if (cleanNumericText.isEmpty) {
      return newValue.copyWith(text: '฿');
    }
    
    // Parse to number and format
    try {
      int number = int.parse(cleanNumericText);
      String formattedText = '฿${NumberFormat('#,###').format(number)}';
      return newValue.copyWith(text: formattedText);
    } catch (e) {
      return newValue;
    }
  }
}

// Number Input Formatter for currency without ฿ symbol
class NumberInputFormatterNoSymbol extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // ถ้า text ว่างเปล่า ให้ return ค่าว่าง
    if (newValue.text.isEmpty) {
      return newValue;
    }
    
    // ถ้า text สั้นกว่าเดิม แสดงว่ากำลังลบ ให้ return ค่าเดิม
    if (newValue.text.length < oldValue.text.length) {
      return newValue;
    }
    
    // Remove all non-digit characters
    String numericText = newValue.text.replaceAll(RegExp(r'[^\d]'), '');
    
    if (numericText.isEmpty) {
      return newValue.copyWith(text: '');
    }
    
    // Parse to number and format
    try {
      int number = int.parse(numericText);
      String formattedText = NumberFormat('#,###').format(number);
      return newValue.copyWith(text: formattedText);
    } catch (e) {
      return newValue;
    }
  }
}

// Simple Number Input Formatter (no formatting, just allow digits)
class SimpleNumberInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Allow only digits
    if (newValue.text.isEmpty) {
      return newValue;
    }
    
    // Remove all non-digit characters
    String numericText = newValue.text.replaceAll(RegExp(r'[^\d]'), '');
    
    return newValue.copyWith(text: numericText);
  }
}

class AddAuctionWidgets {
  // Helper function to format number with commas
  static String formatNumber(String value) {
    if (value.isEmpty) return '0';
    try {
      // Remove any non-digit characters
      final cleanValue = value.replaceAll(RegExp(r'[^\d]'), '');
      if (cleanValue.isEmpty) return '0';
      final number = int.parse(cleanValue);
      return NumberFormat('#,###').format(number);
    } catch (e) {
      return value;
    }
  }

  // Text Field Widget
  static Widget buildTextField({
    required String label,
    required TextEditingController controller,
    required String? Function(String?) validator,
    TextInputType? keyboardType,
    int? maxLines,
    String? hintText,
    void Function(String)? onChanged,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text: label.replaceAll(' *', ''),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: activePalette.text,
                  ),
                ),
                if (label.contains(' *'))
                  TextSpan(
                    text: ' *',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: activePalette.bad,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: controller,
            validator: validator,
            keyboardType: keyboardType,
            maxLines: maxLines ?? 1,
            onChanged: onChanged,
            inputFormatters: keyboardType == TextInputType.number 
                ? [SimpleNumberInputFormatter()]
                : null,
            // กรอบ/พื้นมาจาก InputDecorationTheme ของธีม ให้เหมือนช่องกรอกหน้าอื่น
            decoration: InputDecoration(
              hintText: hintText,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  

  // Quotation Type Dropdown Widget
  static Widget buildQuotationTypeDropdown({
    required List<Map<String, dynamic>> quotationTypes,
    required bool isLoadingQuotationTypes,
    required String? selectedQuotationTypeId,
    required String? selectedQuotationTypeName,
    required Function(String?, String?) onQuotationTypeChanged,
  }) {
    return Container(
      margin: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ประเภทสินค้า',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: activePalette.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: activePalette.line),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: selectedQuotationTypeId,
                hint: isLoadingQuotationTypes
                    ? const Row(
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 8),
                          Text('กำลังโหลด...'),
                        ],
                      )
                    : const Text('เลือกประเภทสินค้า'),
                isExpanded: true,
                items: quotationTypes.map((type) {
                  return DropdownMenuItem<String>(
                    value: type['id'].toString(),
                    child: Text('${type['code']} - ${type['name']}'),
                  );
                }).toList(),
                onChanged: (value) {
                  final selectedType = quotationTypes.firstWhere(
                    (type) => type['id'].toString() == value,
                    orElse: () => {'id': '', 'name': ''},
                  );
                  onQuotationTypeChanged(value, selectedType['name']);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }


  /// ข้อความที่ผู้ขายต้องเห็นตอนตั้งราคา (งานค้าง N2): ราคาที่กรอกเป็นราคาสินค้าอย่างเดียว
  static const shippingNotIncludedText = 'ราคาสินค้าไม่รวมค่าขนส่ง';
  static const shippingNotIncludedDetail = 'ค่าส่งคิดตามที่เลือกในส่วนการจัดส่ง';

  /// แถบแจ้งเตือนสีอ่อนใต้ช่องราคาเริ่มต้น ใช้ทั้งฟอร์มราคา (AS01/AS02) และขายแบบเหมา (AS03)
  static Widget buildShippingNotIncludedNote() {
    return Container(
      key: const ValueKey('shipping_not_included_note'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: activePalette.warnBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: activePalette.warn.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.local_shipping_outlined, size: 18, color: activePalette.warn),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: shippingNotIncludedText,
                    style: TextStyle(fontWeight: FontWeight.w600, color: activePalette.warn),
                  ),
                  TextSpan(
                    text: ' · $shippingNotIncludedDetail',
                    style: TextStyle(color: activePalette.muted),
                  ),
                ],
              ),
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
} 