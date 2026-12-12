// ฟอร์มลงขาย: ส่วนวิธีส่งสินค้าและค่าส่ง · แยกจาก add_auction_widgets.dart ใน L2
import 'package:flutter/material.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'package:flutter/services.dart';
import 'add_auction_widgets.dart';

class AuctionDeliverySection {
  AuctionDeliverySection._();

  // Build Delivery Section
  static Widget build({
    required String? deliveryType,
    required TextEditingController deliveryPriceController,
    required TextEditingController deliveryPricePerKmController,
    required Function(String?) onDeliveryTypeChanged,
    required Function(String) onDeliveryPriceChanged,
    required Function(String) onDeliveryPricePerKmChanged,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: activePalette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: activePalette.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: activePalette.primarySoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.local_shipping,
                  color: activePalette.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'การจัดส่ง',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: activePalette.text,
                      ),
                    ),
                    Text(
                      'เลือกประเภทการจัดส่ง',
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
          
          // Delivery Type Dropdown
          DropdownButtonFormField<String>(
            value: deliveryType,
            decoration: InputDecoration(
              labelText: 'ประเภทการจัดส่ง',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 16,
              ),
              prefixIcon: Icon(Icons.delivery_dining, color: activePalette.primary),
            ),
            items: [
              DropdownMenuItem<String>(
                value: 'free',
                child: Row(
                  children: [
                    Icon(Icons.check_circle_outline, color: activePalette.ok, size: 20),
                    const SizedBox(width: 8),
                    Text('จัดส่งฟรี'),
                  ],
                ),
              ),
              DropdownMenuItem<String>(
                value: 'fixed',
                child: Row(
                  children: [
                    Icon(Icons.attach_money, color: activePalette.warn, size: 20),
                    const SizedBox(width: 8),
                    Text('ส่งราคาเหมา'),
                  ],
                ),
              ),
              DropdownMenuItem<String>(
                value: 'distance',
                child: Row(
                  children: [
                    Icon(Icons.straighten, color: activePalette.accent, size: 20),
                    const SizedBox(width: 8),
                    Text('ส่งตามระยะทาง'),
                  ],
                ),
              ),
            ],
            onChanged: onDeliveryTypeChanged,
          ),
          
          // Conditional Fields based on delivery type
          if (deliveryType == 'fixed') ...[
            const SizedBox(height: 16),
            TextFormField(
              controller: deliveryPriceController,
              keyboardType: TextInputType.number,
              onChanged: onDeliveryPriceChanged,
              decoration: InputDecoration(
                labelText: 'ราคาเหมา (บาท) *',
                hintText: 'เช่น 100',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 16,
                ),
                prefixIcon: Icon(Icons.currency_exchange, color: activePalette.warn),
                suffixText: '฿',
              ),
              inputFormatters: [SimpleNumberInputFormatter()],
            ),
            const SizedBox(height: 12),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: deliveryPriceController,
              builder: (context, value, child) {
                if (value.text.isEmpty) return const SizedBox.shrink();
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: activePalette.warnBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: activePalette.warn.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.calculate, size: 20, color: activePalette.warn),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ราคาการจัดส่ง',
                              style: TextStyle(
                                fontSize: 12,
                                color: activePalette.warn,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '฿${AddAuctionWidgets.formatNumber(value.text)}',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: activePalette.warn,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
          
          if (deliveryType == 'distance') ...[
            const SizedBox(height: 16),
            TextFormField(
              controller: deliveryPricePerKmController,
              keyboardType: TextInputType.number,
              onChanged: onDeliveryPricePerKmChanged,
              decoration: InputDecoration(
                labelText: 'ราคาต่อ กม. (บาท) *',
                hintText: 'เช่น 10',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 16,
                ),
                prefixIcon: Icon(Icons.attach_money, color: activePalette.accent),
                suffixText: '฿/กม.',
              ),
              inputFormatters: [SimpleNumberInputFormatter()],
            ),
            const SizedBox(height: 12),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: deliveryPricePerKmController,
              builder: (context, value, child) {
                if (value.text.isEmpty) return const SizedBox.shrink();
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: activePalette.primarySoft,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: activePalette.accent.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.calculate, size: 20, color: activePalette.accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ราคาการจัดส่ง',
                              style: TextStyle(
                                fontSize: 12,
                                color: activePalette.accent,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '฿${AddAuctionWidgets.formatNumber(value.text)} ต่อ กม.',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: activePalette.accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: activePalette.primarySoft,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: activePalette.accent.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 16, color: activePalette.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ราคาจะคำนวณตามระยะทางจริงที่ลูกค้าต้องการจัดส่ง',
                      style: TextStyle(
                        fontSize: 12,
                        color: activePalette.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          
          if (deliveryType == 'free') ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: activePalette.okBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: activePalette.ok.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle, size: 16, color: activePalette.ok),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'จัดส่งฟรีทั่วประเทศ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: activePalette.ok,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
