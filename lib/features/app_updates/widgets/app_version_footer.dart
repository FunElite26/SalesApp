// lib/features/app_updates/widgets/app_version_footer.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../services/app_update_service.dart';

final _packageInfoProvider = FutureProvider<PackageInfo>((ref) async {
  return PackageInfo.fromPlatform();
});

class AppVersionFooter extends ConsumerWidget {
  const AppVersionFooter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updateState = ref.watch(appUpdateProvider);
    final pkgAsync = ref.watch(_packageInfoProvider);

    final version = updateState.installedVersion.isNotEmpty
        ? updateState.installedVersion
        : (pkgAsync.valueOrNull?.version ?? '');
    final build = updateState.installedBuild > 0
        ? updateState.installedBuild.toString()
        : (pkgAsync.valueOrNull?.buildNumber ?? '');

    if (version.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white60 : const Color(0xFF64748B);

    return GestureDetector(
      onTap: () => ref.read(appUpdateProvider.notifier).checkForUpdate(force: true),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.verified_outlined, size: 13, color: textColor),
            const SizedBox(width: 5),
            Text(
              build.isNotEmpty
                  ? 'IZYHEAT SalesApp • v$version (Build $build)'
                  : 'IZYHEAT SalesApp • v$version',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
