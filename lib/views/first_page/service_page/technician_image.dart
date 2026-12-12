import 'dart:io';
import 'package:e_auction/theme/theme_controller.dart';

import 'package:flutter/material.dart';
import 'package:e_auction/core/app_url.dart';
import 'package:e_auction/services/technician_cm.dart';
import 'package:e_auction/views/first_page/widgets/image_cache_size.dart';

/// รูปช่างอาจเป็นไฟล์ในเครื่องตอนเลือกใหม่ หรือที่อยู่จาก ERP หลังบันทึกแล้ว
/// ใบรับรองทาง cm-api ต้องแนบ token (ไม่ login แสดงกล่อง "เข้าสู่ระบบเพื่อดูใบรับรอง")
Widget technicianImage(
  String source, {
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
}) {
  final broken = Container(
    width: width,
    height: height,
    color: activePalette.surfaceAlt,
    child: const Icon(Icons.broken_image_outlined),
  );
  if (source.startsWith('http') && TechnicianCm.isCertificateUrl(source)) {
    return _CertificateImage(
      url: AppUrl.secure(source),
      width: width,
      height: height,
      fit: fit,
      broken: broken,
    );
  }
  if (source.startsWith('http')) {
    return Image.network(
      AppUrl.secure(source),
      cacheWidth: imageCacheWidth(width),
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, __, ___) => broken,
    );
  }
  return Image.file(
    File(source),
    width: width,
    height: height,
    fit: fit,
    errorBuilder: (_, __, ___) => broken,
  );
}

/// รูปใบรับรองที่ต้อง login: อ่าน token ผ่าน service แล้วโหลดพร้อม header Authorization
class _CertificateImage extends StatefulWidget {
  const _CertificateImage({
    required this.url,
    required this.width,
    required this.height,
    required this.fit,
    required this.broken,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget broken;

  @override
  State<_CertificateImage> createState() => _CertificateImageState();
}

class _CertificateImageState extends State<_CertificateImage> {
  late final Future<Map<String, String>?> _headers = TechnicianCm.certificateImageHeaders();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, String>?>(
      future: _headers,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Container(width: widget.width, height: widget.height, color: activePalette.surfaceAlt);
        }
        final headers = snapshot.data;
        if (headers == null) {
          return Container(
            key: const ValueKey('technician-cert-login'),
            width: widget.width,
            height: widget.height,
            color: activePalette.surfaceAlt,
            padding: const EdgeInsets.all(6),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 20),
                const SizedBox(height: 4),
                Flexible(
                  child: Text(
                    'เข้าสู่ระบบเพื่อดูใบรับรอง',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11),
                    overflow: TextOverflow.fade,
                  ),
                ),
              ],
            ),
          );
        }
        return Image.network(
          widget.url,
          key: const ValueKey('technician-cert-image'),
          headers: headers,
          cacheWidth: imageCacheWidth(widget.width),
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          errorBuilder: (_, __, ___) => widget.broken,
        );
      },
    );
  }
}
