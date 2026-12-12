// ฟอร์มลงขาย: ส่วนเลือกรูปสินค้า · แยกจาก add_auction_widgets.dart ใน L2
import 'package:flutter/material.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'dart:io';
import 'package:flutter/services.dart';

class AuctionImageSection {
  AuctionImageSection._();

  // Image Section Widget
  static Widget build({
    required List<File> selectedImages,
    required VoidCallback onPickImage,
    required VoidCallback onTakePhoto,
    required Function(int) onRemoveImage,
  }) {
    final canAddMore = selectedImages.length < 5;
    
    return Container(
      margin: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'รูปภาพสินค้า',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '(${selectedImages.length}/5)',
                style: TextStyle(
                  fontSize: 14,
                  color: activePalette.muted,
                  fontWeight: FontWeight.normal,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '(ขั้นต่ำ 1 รูป)',
                style: TextStyle(
                  fontSize: 12,
                  color: activePalette.warn,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          
          // Thumbnail Grid
          if (selectedImages.isNotEmpty)
            Container(
              width: double.infinity,
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 1,
                ),
                itemCount: selectedImages.length,
                itemBuilder: (context, index) {
                  return Stack(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: activePalette.line),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.file(
                            selectedImages[index],
                            width: double.infinity,
                            height: double.infinity,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: GestureDetector(
                          onTap: () => onRemoveImage(index),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: activePalette.bad,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.3),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.close,
                              color: Colors.white,
                              size: 16,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          
          // Add Image Buttons
          if (canAddMore) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: onPickImage,
                    icon: const Icon(Icons.photo_library),
                    label: const Text('เลือกจากแกลเลอรี่'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: activePalette.primary,
                      foregroundColor: activePalette.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: onTakePhoto,
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('ถ่ายภาพ'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: activePalette.ok,
                      foregroundColor: activePalette.isDark ? activePalette.bg : activePalette.surface,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 12),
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
                      'เพิ่มรูปภาพครบ 5 รูปแล้ว',
                      style: TextStyle(
                        color: activePalette.warn,
                        fontSize: 14,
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
