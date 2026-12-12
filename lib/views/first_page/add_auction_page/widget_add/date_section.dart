// ฟอร์มลงขาย: ส่วนเลือกวันเวลาเริ่ม/ปิดประมูล · แยกจาก add_auction_widgets.dart ใน L2
import 'package:flutter/material.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';

class AuctionDateSection {
  AuctionDateSection._();

  // Date Section Widget
  static Widget build({
    required DateTime? startDate,
    required DateTime? endDate,
    required VoidCallback onSelectStartDate,
    required VoidCallback onSelectEndDate,
  }) {
    return Container(
      margin: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'วันที่เริ่มและสิ้นสุดการประมูล',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: activePalette.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: activePalette.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.calendar_today, color: activePalette.primary),
                          const SizedBox(width: 8),
                          const Text(
                            'วันที่เริ่ม',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: onSelectStartDate,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: activePalette.bg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: activePalette.line),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.event, color: activePalette.muted),
                              const SizedBox(width: 8),
                              // บรรทัดเดียวเสมอ (จอแคบย่อตัวอักษรลง ไม่ตัดขึ้น 2 บรรทัด)
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    startDate != null
                                        ? DateFormat('dd/MM/yyyy HH:mm')
                                            .format(startDate)
                                        : 'แตะเพื่อเลือก',
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(
                                      color: startDate != null
                                          ? activePalette.text
                                          : activePalette.muted,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: activePalette.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: activePalette.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.calendar_today, color: activePalette.bad),
                          const SizedBox(width: 8),
                          const Text(
                            'วันที่สิ้นสุด',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: onSelectEndDate,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: activePalette.bg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: activePalette.line),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.event, color: activePalette.muted),
                              const SizedBox(width: 8),
                              // บรรทัดเดียวเสมอ (จอแคบย่อตัวอักษรลง ไม่ตัดขึ้น 2 บรรทัด)
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    endDate != null
                                        ? DateFormat('dd/MM/yyyy HH:mm')
                                            .format(endDate)
                                        : 'แตะเพื่อเลือก',
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(
                                      color: endDate != null
                                          ? activePalette.text
                                          : activePalette.muted,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
