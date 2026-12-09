// lib/features/app_updates/screens/app_release_management_screen.dart

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/providers/supabase_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/app_update_models.dart';

final releasePoliciesProvider =
    FutureProvider.autoDispose<List<AppVersionPolicy>>((ref) async {
  final supabase = ref.watch(supabaseClientProvider);
  final rows = await supabase
      .from('app_version_policy')
      .select()
      .eq('platform', 'android')
      .order('release_channel');
  return (rows as List)
      .map((e) => AppVersionPolicy.fromJson(Map<String, dynamic>.from(e)))
      .toList();
});

final releaseHistoryProvider =
    FutureProvider.autoDispose<List<AppReleaseRecord>>((ref) async {
  final supabase = ref.watch(supabaseClientProvider);
  final rows = await supabase
      .from('app_releases')
      .select()
      .eq('platform', 'android')
      .order('build_number', ascending: false)
      .limit(20);
  return (rows as List)
      .map((e) => AppReleaseRecord.fromJson(Map<String, dynamic>.from(e)))
      .toList();
});

final releaseAuditLogsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final supabase = ref.watch(supabaseClientProvider);
  final rows = await supabase
      .from('release_audit_logs')
      .select()
      .order('created_at', ascending: false)
      .limit(20);
  return (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
});

class AppReleaseManagementScreen extends ConsumerStatefulWidget {
  final bool isEmbedded;
  const AppReleaseManagementScreen({super.key, this.isEmbedded = false});

  @override
  ConsumerState<AppReleaseManagementScreen> createState() =>
      _AppReleaseManagementScreenState();
}

class _PickedAbiApk {
  final String abi;
  final String fileName;
  final Uint8List bytes;
  final String sha256;

  const _PickedAbiApk({
    required this.abi,
    required this.fileName,
    required this.bytes,
    required this.sha256,
  });
}

class _AppReleaseManagementScreenState
    extends ConsumerState<AppReleaseManagementScreen> {
  final _versionCtrl = TextEditingController();
  final _buildCtrl = TextEditingController();
  final _minBuildCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String _channel = 'production';
  bool _isMandatory = true;
  bool _sendPush = true;

  static const MethodChannel _updaterChannel =
      MethodChannel('com.izyheat.salesapp/app_updater');

  final Map<String, _PickedAbiApk> _selectedAbiApks = {};
  bool _autoDetectedFromApk = false;
  bool? _apkPackageMatch;
  bool? _apkSignaturesCompatible;
  bool _isUploading = false;

  @override
  void dispose() {
    _versionCtrl.dispose();
    _buildCtrl.dispose();
    _minBuildCtrl.dispose();
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _detectAbiFromFilename(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('arm64-v8a') || lower.contains('arm64')) {
      return 'arm64-v8a';
    }
    if (lower.contains('armeabi-v7a') || lower.contains('armeabi')) {
      return 'armeabi-v7a';
    }
    if (lower.contains('x86_64')) {
      return 'x86_64';
    }
    if (lower.contains('x86')) {
      return 'x86';
    }
    return 'universal';
  }

  Future<void> _pickApk() async {
    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['apk'],
    );
    if (res.isEmpty) return;

    final Map<String, _PickedAbiApk> newlyPicked = {};
    String detectedVersion = '';
    int? detectedBuild;
    bool? pkgMatch;
    bool? sigCompat;
    bool autoDetected = false;

    for (final picked in res) {
      final data = await picked.readAsBytes();
      if (data.isEmpty) continue;

      final abi = _detectAbiFromFilename(picked.name);
      final digest = sha256.convert(data).toString();
      newlyPicked[abi] = _PickedAbiApk(
        abi: abi,
        fileName: picked.name,
        bytes: data,
        sha256: digest,
      );

      if (!autoDetected &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          picked.path != null) {
        try {
          final info = await _updaterChannel.invokeMapMethod<String, dynamic>(
            'verifyApk',
            {'filePath': picked.path},
          );
          if (info != null) {
            detectedVersion = info['versionName']?.toString() ?? '';
            detectedBuild = (info['versionCode'] as num?)?.toInt();
            pkgMatch = info['packageMatch'] == true;
            sigCompat = info['signaturesCompatible'] == true;
            if (detectedVersion.isNotEmpty &&
                detectedBuild != null &&
                detectedBuild > 0) {
              autoDetected = true;
            }
          }
        } catch (_) {}
      }

      if (!autoDetected && _versionCtrl.text.trim().isEmpty) {
        final verMatch =
            RegExp(r'v?(\d+\.\d+\.\d+)').firstMatch(picked.name);
        if (verMatch != null) {
          _versionCtrl.text = verMatch.group(1) ?? '';
        }
      }
    }

    if (newlyPicked.isEmpty) {
      _showSnack('Could not read APK bytes. Please try again.', isError: true);
      return;
    }

    if (!mounted) return;
    setState(() {
      _selectedAbiApks.addAll(newlyPicked);
      if (autoDetected) {
        _autoDetectedFromApk = true;
        _apkPackageMatch = pkgMatch;
        _apkSignaturesCompatible = sigCompat;
        _versionCtrl.text = detectedVersion;
        _buildCtrl.text = detectedBuild.toString();
        _minBuildCtrl.text =
            _isMandatory ? detectedBuild.toString() : '1';
      }
    });
  }

  Future<void> _createAndPublish({required bool publishImmediately}) async {
    final versionName = _versionCtrl.text.trim();
    final buildNum = int.tryParse(_buildCtrl.text.trim());
    final minBuildInput = int.tryParse(_minBuildCtrl.text.trim());
    final title = _titleCtrl.text.trim();
    final notes = _notesCtrl.text.trim();

    if (versionName.isEmpty || buildNum == null || buildNum <= 0) {
      _showSnack('Enter a valid version name and build number.', isError: true);
      return;
    }
    if (_selectedAbiApks.isEmpty) {
      _showSnack('Select at least one signed release APK first.', isError: true);
      return;
    }

    final minBuild =
        _isMandatory ? (minBuildInput ?? buildNum) : (minBuildInput ?? 1);

    setState(() => _isUploading = true);
    try {
      final supabase = ref.read(supabaseClientProvider);
      final Map<String, Map<String, dynamic>> abiVariants = {};

      for (final entry in _selectedAbiApks.entries) {
        final abi = entry.key;
        final apk = entry.value;
        final path = 'android/$_channel/latest-$abi.apk';

        await supabase.storage.from('app-releases').uploadBinary(
              path,
              apk.bytes,
              fileOptions: const FileOptions(
                upsert: true,
                contentType: 'application/vnd.android.package-archive',
              ),
            );

        abiVariants[abi] = {
          'apk_storage_path': path,
          'apk_size_bytes': apk.bytes.length,
          'sha256': apk.sha256,
        };
      }

      // Default top-level fallback (arm64-v8a or universal or first uploaded)
      final defaultKey = abiVariants.containsKey('arm64-v8a')
          ? 'arm64-v8a'
          : (abiVariants.containsKey('universal')
              ? 'universal'
              : abiVariants.keys.first);
      final defaultVariant = abiVariants[defaultKey]!;

      final userId = supabase.auth.currentUser?.id;
      final inserted = await supabase
          .from('app_releases')
          .upsert(
            {
              'platform': 'android',
              'release_channel': _channel,
              'version_name': versionName,
              'build_number': buildNum,
              'min_supported_build': minBuild,
              'release_title':
                  title.isEmpty ? 'SalesApp $versionName' : title,
              'release_notes': notes,
              'apk_storage_path': defaultVariant['apk_storage_path'],
              'apk_size_bytes': defaultVariant['apk_size_bytes'],
              'sha256': defaultVariant['sha256'],
              'abi_variants': abiVariants,
              'is_mandatory': _isMandatory,
              'send_push_notification': _sendPush,
              'status': 'draft',
              if (userId != null) 'created_by': userId,
            },
            onConflict: 'platform,release_channel,build_number',
          )
          .select('id')
          .single();

      final releaseId = inserted['id'].toString();

      if (publishImmediately) {
        await supabase.functions.invoke(
          'publish-app-release',
          body: {'action': 'publish', 'release_id': releaseId},
        );
        _showSnack('Release $versionName ($buildNum) published!');
      } else {
        _showSnack('Draft release $versionName ($buildNum) saved.');
      }

      _refreshAll();
    } catch (e) {
      _showSnack('Release operation failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _publishExistingDraft(String releaseId) async {
    setState(() => _isUploading = true);
    try {
      final supabase = ref.read(supabaseClientProvider);
      await supabase.functions.invoke(
        'publish-app-release',
        body: {'action': 'publish', 'release_id': releaseId},
      );
      _showSnack('Release published and policy updated.');
      _refreshAll();
    } catch (e) {
      _showSnack('Publish failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _showEmergencyPolicyDialog(AppVersionPolicy policy) async {
    final ctrl =
        TextEditingController(text: policy.minSupportedBuild.toString());
    final reasonCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Adjust ${policy.releaseChannel} Min Build'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Latest build: ${policy.latestBuildNumber}. Lowering min supported build unblocks older devices.',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Minimum Supported Build',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Reason (Audit Log)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Update Policy'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    final newMin = int.tryParse(ctrl.text.trim());
    if (newMin == null || newMin < 1) {
      _showSnack('Invalid build number', isError: true);
      return;
    }

    try {
      final supabase = ref.read(supabaseClientProvider);
      await supabase.functions.invoke(
        'publish-app-release',
        body: {
          'action': 'update_policy',
          'platform': policy.platform,
          'release_channel': policy.releaseChannel,
          'min_supported_build': newMin,
          'reason': reasonCtrl.text.trim().isEmpty
              ? 'Admin emergency policy update'
              : reasonCtrl.text.trim(),
        },
      );
      _showSnack('Minimum supported build updated to $newMin.');
      _refreshAll();
    } catch (e) {
      _showSnack('Policy update failed: $e', isError: true);
    }
  }

  void _refreshAll() {
    ref.invalidate(releasePoliciesProvider);
    ref.invalidate(releaseHistoryProvider);
    ref.invalidate(releaseAuditLogsProvider);
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppColors.error : AppColors.success,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider);
    final isSuperAdmin = profile?.isSuperAdmin ?? false;

    if (!isSuperAdmin) {
      return const Center(
        child: Text(
          'Access restricted to Super Administrators.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      );
    }

    final policiesAsync = ref.watch(releasePoliciesProvider);
    final historyAsync = ref.watch(releaseHistoryProvider);
    final auditAsync = ref.watch(releaseAuditLogsProvider);

    final body = RefreshIndicator(
      onRefresh: () async => _refreshAll(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
        children: [
          // Active Policies
          _SectionCard(
            title: 'Active Version Policies',
            icon: Icons.verified_user_outlined,
            child: policiesAsync.when(
              data: (policies) {
                if (policies.isEmpty) {
                  return const Text(
                    'No active release policy published yet.',
                    style: TextStyle(color: AppColors.textSecondary),
                  );
                }
                return Column(
                  children: policies.map((p) {
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${p.releaseChannel.toUpperCase()} • v${p.latestVersionName} (Build ${p.latestBuildNumber})',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        'Min Supported Build: ${p.minSupportedBuild} • ${p.formattedSize}',
                      ),
                      trailing: OutlinedButton(
                        onPressed: () => _showEmergencyPolicyDialog(p),
                        child: const Text('Adjust Min'),
                      ),
                    );
                  }).toList(),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('Error: $e'),
            ),
          ),
          const SizedBox(height: 16),

          // Upload & Publish New Release
          _SectionCard(
            title: 'Publish New Release (Latest APK Only)',
            icon: Icons.cloud_upload_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _channel,
                  decoration: const InputDecoration(
                    labelText: 'Channel',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'production', child: Text('Production')),
                    DropdownMenuItem(value: 'testing', child: Text('Testing')),
                  ],
                  onChanged: (v) =>
                      setState(() => _channel = v ?? 'production'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _isUploading ? null : _pickApk,
                  icon: const Icon(Icons.android),
                  label: Text(
                    _selectedAbiApks.isEmpty
                        ? 'Select Split-per-ABI or Universal APK(s)'
                        : 'Add / Replace APK(s) (${_selectedAbiApks.length} selected)',
                  ),
                ),
                if (_selectedAbiApks.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _selectedAbiApks.entries.map((entry) {
                      final mb = (entry.value.bytes.length / (1024 * 1024))
                          .toStringAsFixed(1);
                      return InputChip(
                        label: Text('${entry.key} ($mb MB)'),
                        onDeleted: _isUploading
                            ? null
                            : () => setState(
                                () => _selectedAbiApks.remove(entry.key)),
                      );
                    }).toList(),
                  ),
                ],
                if (_autoDetectedFromApk) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Auto-Detected: v${_versionCtrl.text} (Build ${_buildCtrl.text})',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Min Supported Build: ${_minBuildCtrl.text} • ${_apkPackageMatch == true ? 'Package OK' : 'Package mismatch!'} • ${_apkSignaturesCompatible == true ? 'Signature OK' : 'Signature mismatch!'}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: (_apkPackageMatch == false ||
                                    _apkSignaturesCompatible == false)
                                ? AppColors.error
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (_selectedAbiApks.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _versionCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Version Name',
                            hintText: '2.1.0',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _buildCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Build Number',
                            hintText: '21',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Update Title',
                    hintText: 'Performance & Bug Fix Update',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description / Release Notes',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Mandatory Update (Force all users)'),
                  subtitle: const Text(
                    'Blocks every user on older/previous installs until they install this APK',
                  ),
                  value: _isMandatory,
                  onChanged: (v) {
                    setState(() {
                      _isMandatory = v;
                      if (_buildCtrl.text.trim().isNotEmpty) {
                        _minBuildCtrl.text = v ? _buildCtrl.text.trim() : '1';
                      }
                    });
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Send FCM Push Notification'),
                  value: _sendPush,
                  onChanged: (v) => setState(() => _sendPush = v),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isUploading
                            ? null
                            : () => _createAndPublish(publishImmediately: false),
                        child: const Text('Save Draft'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _isUploading
                            ? null
                            : () => _createAndPublish(publishImmediately: true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                        ),
                        child: _isUploading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Upload & Publish'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Release History
          _SectionCard(
            title: 'Release History',
            icon: Icons.history,
            child: historyAsync.when(
              data: (releases) {
                if (releases.isEmpty) {
                  return const Text('No releases recorded yet.');
                }
                final df = DateFormat('dd MMM yyyy, hh:mm a');
                return Column(
                  children: releases.map((r) {
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'v${r.versionName} (Build ${r.buildNumber}) • ${r.releaseChannel}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${r.status.toUpperCase()} • Min Build ${r.minSupportedBuild} • ${df.format((r.publishedAt ?? r.createdAt).toLocal())}',
                      ),
                      trailing: r.status == 'draft'
                          ? TextButton(
                              onPressed: () => _publishExistingDraft(r.id),
                              child: const Text('Publish'),
                            )
                          : null,
                    );
                  }).toList(),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('Error: $e'),
            ),
          ),
          const SizedBox(height: 16),

          // Audit Logs
          _SectionCard(
            title: 'Release Audit Logs',
            icon: Icons.receipt_long_outlined,
            child: auditAsync.when(
              data: (logs) {
                if (logs.isEmpty) {
                  return const Text('No audit logs yet.');
                }
                final df = DateFormat('dd MMM yyyy, hh:mm a');
                return ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: logs.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 12, color: AppColors.border),
                    itemBuilder: (context, index) {
                      final l = logs[index];
                      final dt =
                          DateTime.tryParse(l['created_at']?.toString() ?? '')
                              ?.toLocal();
                      final detailsText = _formatAuditDetails(l['details']);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                l['action']?.toString().toUpperCase() ?? '',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              if (dt != null)
                                Text(
                                  df.format(dt),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                            ],
                          ),
                          if (detailsText.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              detailsText,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('Error: $e'),
            ),
          ),
        ],
      ),
    );

    if (widget.isEmbedded) return body;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('App Release Management')),
      body: body,
    );
  }

  String _formatAuditDetails(dynamic details) {
    if (details is! Map) return details?.toString() ?? '';
    final parts = <String>[];
    if (details['version_name'] != null) {
      parts.add('v${details['version_name']}');
    }
    if (details['build_number'] != null) {
      parts.add('Build ${details['build_number']}');
    }
    if (details['min_supported_build'] != null) {
      parts.add('Min ${details['min_supported_build']}');
    }
    if (details['channel'] != null) {
      parts.add('${details['channel']}');
    }
    if (details['reason'] != null) {
      parts.add('${details['reason']}');
    }
    if (details['topic'] != null) {
      final sent = details['sent'] == true ? 'sent' : 'failed';
      parts.add('FCM ${details['topic']} ($sent)');
    }
    return parts.isEmpty ? details.toString() : parts.join(' • ');
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}
