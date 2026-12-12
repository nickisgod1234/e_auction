// ฟอร์มลงขาย: ส่วนราคาเริ่มต้น ขั้นต่ำ และราคาประเมิน · แยกจาก add_auction_widgets.dart ใน L2
import 'package:flutter/material.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import 'package:e_auction/utils/format.dart';
import 'add_auction_methods.dart';
import 'add_auction_widgets.dart';

class AuctionPriceSection {
  AuctionPriceSection._();

  // Combined Price Section Widget
  static Widget build({
    required TextEditingController startingPriceController,
    required TextEditingController minIncrementController,
    required bool isPercentage,
    required double percentageValue,
    required double currentPrice,
    required bool hasStartingPrice,
    required Function(String) onStartingPriceChanged,
    required Function(String) onMinIncrementChanged,
    required ValueChanged<bool> onPercentageChanged,
    required ValueChanged<double> onPercentageValueChanged,
    // เพิ่ม parameters สำหรับการคำนวณราคา
    TextEditingController? costPriceController,
    TextEditingController? quantityController,
    Function(String)? onCostPriceChanged,
    Function(String)? onQuantityChanged,
    required BuildContext context,
    required bool showCostCalculation,
    required ValueChanged<bool> onShowCostCalculationChanged,
  }) {
    // คำนวณขั้นต่ำการเพิ่ม
    double minIncrement;
    if (isPercentage) {
      minIncrement = currentPrice * percentageValue / 100;
    } else {
      try {
        minIncrement = double.tryParse(minIncrementController.text) ?? 0;
      } catch (e) {
        minIncrement = 0;
      }
    }

    return Container(
      margin: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ข้อมูลราคา',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.bp.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.bp.line),
            ),
            child: Column(
              children: [
                // Cost Calculation Section
                if (costPriceController != null && quantityController != null) ...[
                  // Toggle Button
                  Container(
                    width: double.infinity,
                    child: InkWell(
                      onTap: () => onShowCostCalculationChanged(!showCostCalculation),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: context.bp.warnBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: context.bp.warn.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.calculate, color: context.bp.warn, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'คำนวณราคาขายอัตโนมัติ',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: context.bp.warn,
                                ),
                                maxLines: 2,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: context.bp.warnBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: context.bp.warn.withValues(alpha: 0.4)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    showCostCalculation ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                                    color: context.bp.warn,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'ตัวเลือก',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: context.bp.warn,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  
                  // Expandable Content
                  if (showCostCalculation) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: context.bp.warnBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: context.bp.warn.withValues(alpha: 0.4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 12),
                          
                          // Cost Price Input
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'ราคาทุนต่อชิ้น (บาท)',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    TextFormField(
                                      controller: costPriceController,
                                      keyboardType: TextInputType.number,
                                      onChanged: onCostPriceChanged,
                                      inputFormatters: [SimpleNumberInputFormatter()],
                                      decoration: InputDecoration(
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        contentPadding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 6,
                                        ),
                                        hintText: 'เช่น 10',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'จำนวนชิ้น',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    TextFormField(
                                      controller: quantityController,
                                      keyboardType: TextInputType.number,
                                      onChanged: onQuantityChanged,
                                      inputFormatters: [SimpleNumberInputFormatter()],
                                      decoration: InputDecoration(
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        contentPadding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 6,
                                        ),
                                        hintText: 'เช่น 100',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          
                          const SizedBox(height: 12),
                          
                          // Calculation Result
                          Builder(
                            builder: (context) {
                              final costPrice = double.tryParse(costPriceController.text.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
                              final quantity = double.tryParse(quantityController.text.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
                              final totalCost = costPrice * quantity;
                              final suggestedPrice = totalCost * 0.2; // 20% ของต้นทุน
                              final suggestedMinIncrement = suggestedPrice * 0.2; // 20% ของราคาขาย
                              
                              return Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: context.bp.surface,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: context.bp.warn.withValues(alpha: 0.4)),
                                ),
                                child: Column(
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Text('ต้นทุนรวม:', style: TextStyle(fontSize: 12)),
                                        Text('฿${NumberFormat('#,###').format(totalCost)}', 
                                             style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Text('ราคาขายแนะนำ (20%):', style: TextStyle(fontSize: 12)),
                                        Text('฿${NumberFormat('#,###').format(suggestedPrice)}', 
                                             style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.bp.warn)),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Text('ขั้นต่ำที่ใช้Bidแนะนำ (20%):', style: TextStyle(fontSize: 12)),
                                        Text('฿${NumberFormat('#,###').format(suggestedMinIncrement)}', 
                                             style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.bp.primary)),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                          
                          const SizedBox(height: 8),
                          
                          // Apply Button
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                final costPrice = double.tryParse(costPriceController.text.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
                                final quantity = double.tryParse(quantityController.text.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
                                final totalCost = costPrice * quantity;
                                final suggestedPrice = totalCost * 0.2;
                                final suggestedMinIncrement = suggestedPrice * 0.2; // 20% ของราคาขาย
                                
                                if (suggestedPrice > 0) {
                                  startingPriceController.text = suggestedPrice.toInt().toString();
                                  onStartingPriceChanged(suggestedPrice.toInt().toString());
                                  
                                  // ตั้งค่าขั้นต่ำการเพิ่มเป็น 20% ของราคาขาย
                                  if (suggestedMinIncrement > 0) {
                                    // ตั้งค่าขั้นต่ำการเพิ่มในช่อง
                                    minIncrementController.text = suggestedMinIncrement.toInt().toString();
                                    onMinIncrementChanged(suggestedMinIncrement.toInt().toString());
                                    
                                    // แสดง SnackBar แจ้งเตือน
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('ตั้งค่าขั้นต่ำการเพิ่ม: ฿${NumberFormat('#,###').format(suggestedMinIncrement.toInt())} (20% ของราคาขาย)'),
                                        backgroundColor: context.bp.primary,
                                        duration: Duration(seconds: 3),
                                      ),
                                    );
                                  }
                                }
                              },
                              icon: Icon(Icons.auto_fix_high, size: 16),
                              label: const Text('ใช้ราคาขายแนะนำ'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: context.bp.warn,
                                foregroundColor: context.bp.isDark ? context.bp.bg : context.bp.surface,
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
                
                // Starting Price Input
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RichText(
                      text: TextSpan(
                        children: [
                          TextSpan(
                            text: 'ราคาขายเริ่มต้น (บาท)',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: context.bp.text,
                            ),
                          ),
                          TextSpan(
                            text: ' *',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: context.bp.bad,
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
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    AddAuctionWidgets.buildShippingNotIncludedNote(),
                  ],
                ),
                
                const SizedBox(height: 16),
                
                // Min Increment Section
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ขั้นต่ำการเพิ่มราคา',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    
                    // Radio Buttons
                    Row(
                      children: [
                        Radio<bool>(
                          value: false,
                          groupValue: isPercentage,
                          onChanged: hasStartingPrice ? (value) => onPercentageChanged(value!) : null,
                        ),
                        Text(
                          'จำนวนเงินคงที่',
                          style: TextStyle(
                            color: hasStartingPrice ? context.bp.text : context.bp.muted,
                          ),
                        ),
                        const SizedBox(width: 20),
                        Radio<bool>(
                          value: true,
                          groupValue: isPercentage,
                          onChanged: hasStartingPrice ? (value) => onPercentageChanged(value!) : null,
                        ),
                        Text(
                          'เปอร์เซ็นต์',
                          style: TextStyle(
                            color: hasStartingPrice ? context.bp.text : context.bp.muted,
                          ),
                        ),
                      ],
                    ),
                    
                    const SizedBox(height: 12),
                    
                    // Input Fields
                    if (isPercentage) ...[
                      // Percentage Slider
                      Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('${percentageValue.toInt()}%'),
                              Text('฿${NumberFormat('#,###').format(currentPrice * percentageValue / 100)}'),
                            ],
                          ),
                          Slider(
                            value: percentageValue,
                            min: 1.0,
                            max: 20.0,
                            divisions: 19, // เปลี่ยนจาก 199 เป็น 19 เพื่อให้เพิ่มทีละ 1
                            onChanged: hasStartingPrice ? (value) => onPercentageValueChanged(value) : null,
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: const [
                              Text('1%'),
                              Text('20%'),
                            ],
                          ),
                        ],
                      ),
                    ] else ...[
                      // Fixed Amount Input
                      TextFormField(
                        controller: minIncrementController,
                        keyboardType: TextInputType.number,
                        onChanged: hasStartingPrice ? onMinIncrementChanged : null,
                        enabled: hasStartingPrice,
                        validator: (value) => hasStartingPrice
                            ? AddAuctionMethods.validateMinIncrement(value, currentPrice)
                            : null,
                        inputFormatters: hasStartingPrice ? [SimpleNumberInputFormatter()] : null,
                        decoration: InputDecoration(
                          labelText: 'ขั้นต่ำการเพิ่มราคา (บาท)',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          prefixText: '฿',
                          hintText: hasStartingPrice ? null : 'กรุณากรอกราคาเริ่มต้นก่อน',
                        ),
                      ),
                    ],
                    
                    // Info Card
                    if (hasStartingPrice) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: context.bp.okBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: context.bp.ok.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, color: context.bp.ok, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'ขั้นต่ำการเพิ่ม: ${Format.formatCurrency(minIncrement)}${isPercentage ? ' (${percentageValue.toInt()}%)' : ''}',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: context.bp.ok,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: context.bp.warnBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: context.bp.warn.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, color: context.bp.warn, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'กรุณากรอกราคาเริ่มต้นก่อนเพื่อตั้งค่าขั้นต่ำการเพิ่ม',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: context.bp.warn,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
