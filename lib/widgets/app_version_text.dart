import 'package:flutter/material.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:package_info_plus/package_info_plus.dart';

class AppVersionText extends StatelessWidget {
  const AppVersionText({Key? key, this.includeBuild = true}) : super(key: key);

  final bool includeBuild;

  // Cached so rebuilds of the home screen don't re-query the platform.
  static final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: _info,
      builder: (context, snapshot) {
        final info = snapshot.data;
        if (info == null) return const SizedBox.shrink();
        return Text(
          includeBuild
              ? 'เวอร์ชัน ${info.version} (${info.buildNumber})'
              : 'เวอร์ชัน ${info.version}',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: context.bp.muted),
        );
      },
    );
  }
}
