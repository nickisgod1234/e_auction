import 'package:flutter/material.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:e_auction/views/first_page/widgets/image_cache_size.dart';

class AuctionImageWidget extends StatelessWidget {
  final String? imagePath;
  final double width;
  final double height;
  final BoxFit fit;
  final BorderRadius? borderRadius;

  const AuctionImageWidget({
    super.key,
    required this.imagePath,
    this.width = 80,
    this.height = 80,
    this.fit = BoxFit.cover,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    // ไม่มีรูป: วาดกรอบตามธีมแทนรูป noimage.jpg (ในรูปเป็นภาษาอังกฤษ "No Image available" พื้นขาว · รายงานไล่ใช้แอปข้อ 13)
    if (imagePath == null || imagePath!.isEmpty || imagePath == 'assets/images/noimage.jpg') {
      return _buildPlaceholder(showText: true);
    }

    final isUrl = imagePath!.startsWith('http://') || imagePath!.startsWith('https://');

    Widget imageWidget;
    if (isUrl) {
      imageWidget = CachedNetworkImage(

        imageUrl: imagePath!,
        memCacheWidth: imageCacheWidth(width),
        width: width,
        height: height,
        fit: fit,
        placeholder: (context, url) => _buildPlaceholder(),
        errorWidget: (context, url, error) => _buildPlaceholder(),
        fadeInDuration: const Duration(milliseconds: 200),
      );
    } else {
      imageWidget = Image.asset(
        imagePath!,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (context, error, stackTrace) {
          return _buildPlaceholder();
        },
      );
    }

    if (borderRadius != null) {
      return ClipRRect(
        borderRadius: borderRadius!,
        child: imageWidget,
      );
    }

    return imageWidget;
  }

  Widget _buildPlaceholder({bool showText = false}) {
    // หน้ารายละเอียดส่ง width = double.infinity เดิมได้ขนาดไอคอนไม่จำกัด วาดไม่ได้เมื่อรูปโหลดไม่ขึ้น
    final iconSize = ((width.isFinite ? width : (height.isFinite ? height : 160)) * 0.3).clamp(16.0, 96.0);
    // ข้อความใต้ไอคอนเฉพาะกรอบที่สูงพอ (รูปเล็กในรายการแสดงแค่ไอคอน)
    final withText = showText && (!height.isFinite || height >= 100);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: activePalette.surfaceAlt,
        borderRadius: borderRadius,
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              showText ? Icons.image_outlined : Icons.image_not_supported,
              color: activePalette.muted,
              size: withText ? iconSize.clamp(16.0, 56.0) : iconSize,
            ),
            if (withText) ...[
              const SizedBox(height: 6),
              Text('ไม่มีรูปสินค้า', style: TextStyle(color: activePalette.muted, fontSize: 13)),
            ],
          ],
        ),
      ),
    );
  }
}

// Helper function สำหรับ backward compatibility
Widget buildAuctionImage(String? imagePath, {
  double width = 80,
  double height = 80,
  BoxFit fit = BoxFit.cover,
  BorderRadius? borderRadius,
}) {
  return AuctionImageWidget(
    imagePath: imagePath,
    width: width,
    height: height,
    fit: fit,
    borderRadius: borderRadius,
  );
} 