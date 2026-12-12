// ฟอร์มลงขาย: ส่วนขายแบบลดจำนวน AS03 · แยกจาก add_auction_widgets.dart ใน L2
import 'package:flutter/material.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import 'package:e_auction/utils/format.dart';
import 'add_auction_methods.dart';
import 'add_auction_widgets.dart';

class AuctionBulkSaleSection {
  AuctionBulkSaleSection._();

  // Bulk Sale Section for AS03 Widget
  static Widget build({
    required TextEditingController startingPriceController,
    required TextEditingController maxQuantityController,
    required Function(String) onStartingPriceChanged,
  }) {
    return Container(
      margin: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with icon
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: activePalette.warnBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.inventory_2,
                  color: activePalette.warn,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'การขายสินค้าแบบเหมา',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'ขายเป็นชุด ราคาเดียว ไม่มีการประมูล',
                      style: TextStyle(
                        fontSize: 12,
                        color: activePalette.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          
          // Info Card
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: activePalette.warnBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: activePalette.warn.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: activePalette.warn, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'ตัวอย่าง: ขายเก้าอี้ 20 ตัว ราคาเหมา 1,000 บาท - ผู้ซื้อจะลงชื่อเพื่อจองสินค้าจนกว่าสินค้าจะครบจำนวนหรือหมดเวลาก่อน',
                    style: TextStyle(
                      fontSize: 12,
                      color: activePalette.warn,
                    ),
                  ),
                ),
              ],
            ),
          ),
          
          const SizedBox(height: 16),
          
          // Quantity Fields
          const Text(
            'จำนวนสินค้า',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          AddAuctionWidgets.buildTextField(
            label: 'จำนวนสินค้าทั้งหมด *',
            controller: maxQuantityController,
            keyboardType: TextInputType.number,
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'กรุณากรอกจำนวนสินค้าทั้งหมด';
              }
              final quantity = int.tryParse(value);
              if (quantity == null || quantity <= 0) {
                return 'กรุณากรอกจำนวนสินค้าที่ถูกต้อง';
              }
              return null;
            },
          ),
          
          const SizedBox(height: 16),
          
          // Bulk Price Field
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: activePalette.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: activePalette.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: 'ราคาเหมาทั้งหมด (บาท)',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: activePalette.text,
                        ),
                      ),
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
                  controller: startingPriceController,
                  keyboardType: TextInputType.number,
                  onChanged: onStartingPriceChanged,
                  validator: AddAuctionMethods.validatePrice,
                  inputFormatters: [SimpleNumberInputFormatter()],
                  decoration: InputDecoration(
                    hintText: 'เช่น 1000',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    prefixText: '฿',
                  ),
                ),
                const SizedBox(height: 8),
                AddAuctionWidgets.buildShippingNotIncludedNote(),
                const SizedBox(height: 12),
                // Price Display
                if (startingPriceController.text.isNotEmpty)
                  Builder(
                    builder: (context) {
                      final price = double.tryParse(startingPriceController.text.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
                      final quantity = int.tryParse(maxQuantityController.text) ?? 0;
                      final pricePerUnit = quantity > 0 ? price / quantity : 0;
                      
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [activePalette.warnBg, activePalette.warnBg],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: activePalette.warn.withValues(alpha: 0.4)),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'ราคาเหมาทั้งชุด:',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  Format.formatCurrency(price),
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: activePalette.warn,
                                  ),
                                ),
                              ],
                            ),
                            if (quantity > 0) ...[
                              const SizedBox(height: 8),
                              Divider(color: activePalette.warn.withValues(alpha: 0.4)),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'ราคาต่อชิ้น (${NumberFormat('#,###').format(quantity)} ชิ้น):',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: activePalette.muted,
                                    ),
                                  ),
                                  Text(
                                    Format.formatCurrency(pricePerUnit),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: activePalette.text,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
