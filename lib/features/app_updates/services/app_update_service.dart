// lib/features/app_updates/services/app_update_service.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/providers/supabase_provider.dart';
import '../models/app_update_models.dart';

/// Feature flag for Module A (Automatic Application Updates).
final appUpdateFeatureEnabledProvider = Provider<bool>((ref) => true);

/// Active release channel ('production' or 'testing').
final appReleaseChannelProvider = StateProvider<String>((ref) => 'production');

final appUpdateProvider =
    NotifierProvider<AppUpdateNotifier, AppUpdateState>(AppUpdateNotifier.new);

class AppUpdateNotifier extends Notifier<AppUpdateState> {
  static const MethodChannel _updaterChannel =
      MethodChannel('com.izyheat.salesapp/app_updater');

  static const String _cachePolicyKey = 'cached_app_version_policy_v1';
  static const String _cacheTimestampKey = 'cached_app_version_policy_at_v1';
  static const String _completedReleaseIdKey = 'completed_app_release_id_v1';
  static const Duration _offlineGracePeriod = Duration(hours: 24);

  bool _isChecking = false;
  http.Client? _downloadClient;
  List<String> _supportedAbis = const [];

  @override
  AppUpdateState build() {
    // Trigger initial check asynchronously on startup
    Future.microtask(() => checkForUpdate());
    return const AppUpdateState(status: UpdateGateStatus.loading);
  }

  /// Checks the authoritative version policy from Supabase.
  /// Enforces cached mandatory updates even offline and bounds offline grace.
  Future<void> checkForUpdate({bool force = false}) async {
    if (!ref.read(appUpdateFeatureEnabledProvider)) {
      state = state.copyWith(status: UpdateGateStatus.current);
      return;
    }

    // Only enforce Android APK updates on Android devices
    if (kIsWeb || !Platform.isAndroid) {
      state = state.copyWith(status: UpdateGateStatus.current);
      return;
    }

    // Don't interrupt an active download/verification/install flow unless forced
    if (!force &&
        (state.status == UpdateGateStatus.downloading ||
            state.status == UpdateGateStatus.verifying ||
            state.status == UpdateGateStatus.installing)) {
      return;
    }

    if (_isChecking) return;
    _isChecking = true;

    try {
      final pkg = await PackageInfo.fromPlatform();
      final installedVersion = pkg.version;
      final installedBuild = int.tryParse(pkg.buildNumber) ?? 1;
      final channel = ref.read(appReleaseChannelProvider);

      state = state.copyWith(
        installedVersion: installedVersion,
        installedBuild: installedBuild,
        clearError: true,
      );

      final policy = await _fetchAuthoritativePolicy(channel);
      if (policy != null) {
        await _cachePolicy(policy);
        await _evaluatePolicy(
          policy: policy,
          installedBuild: installedBuild,
          channel: channel,
        );
      } else {
        // No policy published yet on backend -> allow app to run normally
        state = state.copyWith(
          status: UpdateGateStatus.current,
          isMandatoryFlow: false,
        );
      }
    } catch (e) {
      debugPrint('⚠️ [AppUpdate] Policy check failed: $e');
      await _handleOfflineFallback();
    } finally {
      _isChecking = false;
    }
  }

  Future<AppVersionPolicy?> _fetchAuthoritativePolicy(String channel) async {
    final supabase = ref.read(supabaseClientProvider);
    try {
      final res = await supabase.functions
          .invoke(
            'get-app-version-policy',
            body: {
              'platform': 'android',
              'channel': channel,
              'include_download_url': false,
            },
          )
          .timeout(const Duration(seconds: 8));

      final data = res.data;
      if (data is Map && data['policy'] is Map) {
        return AppVersionPolicy.fromJson(
          Map<String, dynamic>.from(data['policy'] as Map),
        );
      }
      if (data is Map && data.containsKey('policy') && data['policy'] == null) {
        return null;
      }
    } catch (e) {
      debugPrint('Edge function policy fetch fallback to table: $e');
    }

    // Direct table fallback (public read RLS on app_version_policy)
    final row = await supabase
        .from('app_version_policy')
        .select()
        .eq('platform', 'android')
        .eq('release_channel', channel)
        .maybeSingle()
        .timeout(const Duration(seconds: 8));

    if (row == null) return null;
    return AppVersionPolicy.fromJson(row);
  }

  Future<void> _evaluatePolicy({
    required AppVersionPolicy policy,
    required int installedBuild,
    required String channel,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final completedReleaseId = prefs.getString(_completedReleaseIdKey);

    int? installedAtMs;
    try {
      final info =
          await _updaterChannel.invokeMapMethod<String, dynamic>('getInstalledAppInfo');
      installedAtMs = (info?['lastUpdateTime'] as num?)?.toInt();
      final rawAbis = info?['supportedAbis'];
      if (rawAbis is List) {
        _supportedAbis = rawAbis.map((e) => e.toString()).toList();
      }
    } catch (_) {}

    final isMandatoryPolicy =
        policy.minSupportedBuild >= policy.latestBuildNumber;
    final policyUpdatedMs = policy.updatedAt.millisecondsSinceEpoch;
    final installedBeforePublish =
        installedAtMs != null && installedAtMs < policyUpdatedMs;

    // Force update if:
    // 1. Installed build is below minimum supported build, OR
    // 2. This is a mandatory release published AFTER the user's current APK was
    //    installed and the user hasn't completed this release_id yet.
    final needsMandatoryUpdate = installedBuild < policy.minSupportedBuild ||
        (isMandatoryPolicy &&
            installedBeforePublish &&
            policy.latestReleaseId != null &&
            completedReleaseId != policy.latestReleaseId);

    if (needsMandatoryUpdate) {
      state = state.copyWith(
        status: UpdateGateStatus.mandatoryUpdate,
        policy: policy,
        isMandatoryFlow: true,
        optionalDismissed: false,
      );
      _recordEvent(
        policy: policy,
        installedBuild: installedBuild,
        eventType: 'prompted',
      );
      return;
    }

    if (installedBuild < policy.latestBuildNumber) {
      state = state.copyWith(
        status: UpdateGateStatus.optionalUpdate,
        policy: policy,
        isMandatoryFlow: false,
      );
      _recordEvent(
        policy: policy,
        installedBuild: installedBuild,
        eventType: 'prompted',
      );
      return;
    }

    // Current or newer build installed (mark this release_id completed if up-to-date)
    if (policy.latestReleaseId != null && !installedBeforePublish) {
      await prefs.setString(_completedReleaseIdKey, policy.latestReleaseId!);
    }
    await _cleanupCachedApks();
    state = state.copyWith(
      status: UpdateGateStatus.current,
      policy: policy,
      isMandatoryFlow: false,
    );
  }

  Future<void> _handleOfflineFallback() async {
    final prefs = await SharedPreferences.getInstance();
    final rawPolicy = prefs.getString(_cachePolicyKey);
    final cachedAtStr = prefs.getString(_cacheTimestampKey);

    if (rawPolicy != null) {
      try {
        final cached = AppVersionPolicy.fromJson(
          jsonDecode(rawPolicy) as Map<String, dynamic>,
        );
        // Never allow offline bypass if cached policy already requires mandatory update
        if (state.installedBuild < cached.minSupportedBuild) {
          state = state.copyWith(
            status: UpdateGateStatus.mandatoryUpdate,
            policy: cached,
            isMandatoryFlow: true,
            errorMessage:
                'A mandatory update is required. Connect to the internet to download it.',
          );
          return;
        }

        if (cachedAtStr != null) {
          final cachedAt = DateTime.tryParse(cachedAtStr);
          if (cachedAt != null &&
              DateTime.now().difference(cachedAt) <= _offlineGracePeriod) {
            state = state.copyWith(
              status: UpdateGateStatus.current,
              policy: cached,
              isMandatoryFlow: false,
            );
            return;
          }
        }
      } catch (_) {}
    }

    // Offline grace expired or no cached policy -> allow current if never checked?
    // Per PRD: bounded offline grace period; if expired and still offline, block with unavailable state.
    if (cachedAtStr != null) {
      state = state.copyWith(
        status: UpdateGateStatus.unavailable,
        isMandatoryFlow: true,
        errorMessage:
            'Unable to verify app version policy. Please connect to the internet and retry.',
      );
    } else {
      // First-ever launch offline without any cached policy: don't brick initial setup
      state = state.copyWith(
        status: UpdateGateStatus.current,
        isMandatoryFlow: false,
      );
    }
  }

  Future<void> _cachePolicy(AppVersionPolicy policy) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cachePolicyKey, jsonEncode(policy.toJson()));
      await prefs.setString(
        _cacheTimestampKey,
        DateTime.now().toIso8601String(),
      );
    } catch (_) {}
  }

  void dismissOptionalUpdate() {
    if (state.isMandatoryFlow) return;
    state = state.copyWith(optionalDismissed: true);
  }

  /// Downloads, verifies SHA-256 + Android package/signature, and launches installer.
  Future<void> startUpdateDownloadAndInstall() async {
    final policy = state.policy;
    if (policy == null) return;

    final isMandatory = state.installedBuild < policy.minSupportedBuild ||
        policy.minSupportedBuild >= policy.latestBuildNumber;
    final resolvedVariant = policy.resolveVariant(_supportedAbis);

    state = state.copyWith(
      status: UpdateGateStatus.downloading,
      downloadProgress: 0.0,
      downloadedBytes: 0,
      totalBytes: resolvedVariant.apkSizeBytes > 0
          ? resolvedVariant.apkSizeBytes
          : policy.apkSizeBytes,
      isMandatoryFlow: isMandatory,
      clearError: true,
    );

    _recordEvent(
      policy: policy,
      installedBuild: state.installedBuild,
      eventType: 'download_started',
    );

    try {
      final downloadInfo = await _getSignedDownloadInfo(policy);
      final downloadUrl = downloadInfo.url;
      final expectedSha256 = downloadInfo.sha256.isNotEmpty
          ? downloadInfo.sha256
          : resolvedVariant.sha256;
      final expectedTotalBytes = downloadInfo.sizeBytes > 0
          ? downloadInfo.sizeBytes
          : resolvedVariant.apkSizeBytes;

      final apkFile = await _downloadApk(
        downloadUrl,
        policy,
        expectedTotalBytes: expectedTotalBytes,
      );

      state = state.copyWith(
        status: UpdateGateStatus.verifying,
        downloadProgress: 1.0,
        downloadedApkPath: apkFile.path,
      );

      // 1. Verify SHA-256 checksum
      final actualSha = await _computeFileSha256(apkFile);
      if (expectedSha256.isNotEmpty &&
          actualSha.toLowerCase() != expectedSha256.toLowerCase()) {
        await apkFile.delete().catchError((_) => apkFile);
        _recordEvent(
          policy: policy,
          installedBuild: state.installedBuild,
          eventType: 'hash_mismatch',
          errorMessage: 'Expected $expectedSha256, got $actualSha',
        );
        state = state.copyWith(
          status: UpdateGateStatus.failed,
          errorMessage:
              'Downloaded APK failed integrity verification (SHA-256 mismatch). Please retry.',
        );
        return;
      }

      // 2. Verify package identity, build number, and signing certificate compatibility
      final verifyResult = await _updaterChannel.invokeMapMethod<String, dynamic>(
        'verifyApk',
        {'filePath': apkFile.path},
      );

      if (verifyResult == null || verifyResult['packageMatch'] != true) {
        await apkFile.delete().catchError((_) => apkFile);
        state = state.copyWith(
          status: UpdateGateStatus.failed,
          errorMessage: 'APK package ID does not match this application.',
        );
        return;
      }

      final apkBuild = (verifyResult['versionCode'] as num?)?.toInt() ?? 0;
      if (apkBuild < state.installedBuild) {
        await apkFile.delete().catchError((_) => apkFile);
        state = state.copyWith(
          status: UpdateGateStatus.failed,
          errorMessage:
              'Downloaded APK build ($apkBuild) is older than installed build (${state.installedBuild}).',
        );
        return;
      }

      if (verifyResult['signaturesCompatible'] == false) {
        await apkFile.delete().catchError((_) => apkFile);
        state = state.copyWith(
          status: UpdateGateStatus.failed,
          errorMessage:
              'APK signing certificate does not match the installed app. Contact IT/Admin for a clean reinstall.',
        );
        return;
      }

      _recordEvent(
        policy: policy,
        installedBuild: state.installedBuild,
        eventType: 'download_completed',
      );

      // 3. Check install permission & launch installer
      await launchInstallerForDownloadedApk();
    } catch (e) {
      debugPrint('❌ [AppUpdate] Download/verify failed: $e');
      _recordEvent(
        policy: policy,
        installedBuild: state.installedBuild,
        eventType: 'download_failed',
        errorMessage: e.toString(),
      );
      state = state.copyWith(
        status: UpdateGateStatus.failed,
        errorMessage: _friendlyDownloadError(e),
      );
    }
  }

  Future<void> launchInstallerForDownloadedApk() async {
    final apkPath = state.downloadedApkPath;
    final policy = state.policy;
    if (apkPath == null || !await File(apkPath).exists()) {
      state = state.copyWith(
        status: UpdateGateStatus.failed,
        errorMessage: 'Update file not found. Please download again.',
      );
      return;
    }

    try {
      final canInstall =
          await _updaterChannel.invokeMethod<bool>('canRequestPackageInstalls') ??
              true;
      if (!canInstall) {
        state = state.copyWith(
          status: UpdateGateStatus.permissionRequired,
          clearError: true,
        );
        return;
      }

      state = state.copyWith(
        status: UpdateGateStatus.installing,
        clearError: true,
      );

      if (policy != null) {
        _recordEvent(
          policy: policy,
          installedBuild: state.installedBuild,
          eventType: 'install_launched',
        );
      }

      await _updaterChannel.invokeMethod('installApk', {'filePath': apkPath});
    } catch (e) {
      state = state.copyWith(
        status: UpdateGateStatus.failed,
        errorMessage: 'Could not launch Android installer: $e',
      );
    }
  }

  Future<void> openInstallPermissionSettings() async {
    try {
      await _updaterChannel.invokeMethod('openInstallPermissionSettings');
    } catch (e) {
      state = state.copyWith(
        errorMessage: 'Unable to open Android install permission settings: $e',
      );
    }
  }

  /// Called when the app resumes from background (e.g., returning from Android
  /// settings or the package installer).
  Future<void> onAppResumed() async {
    if (kIsWeb || !Platform.isAndroid) return;

    if (state.status == UpdateGateStatus.permissionRequired) {
      final canInstall =
          await _updaterChannel.invokeMethod<bool>('canRequestPackageInstalls') ??
              false;
      if (canInstall) {
        await launchInstallerForDownloadedApk();
        return;
      }
    }

    if (state.status == UpdateGateStatus.installing) {
      // User returned from installer without replacing process (e.g. cancelled)
      final pkg = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(pkg.buildNumber) ?? state.installedBuild;
      final policy = state.policy;
      if (policy != null && currentBuild < policy.minSupportedBuild) {
        _recordEvent(
          policy: policy,
          installedBuild: currentBuild,
          eventType: 'install_cancelled',
        );
        state = state.copyWith(
          status: UpdateGateStatus.readyToInstall,
          installedBuild: currentBuild,
          installedVersion: pkg.version,
          errorMessage:
              'Installation was not completed. Tap "Install Update" to continue.',
        );
        return;
      }
    }

    await checkForUpdate();
  }

  Future<({String url, String sha256, int sizeBytes})> _getSignedDownloadInfo(
      AppVersionPolicy policy) async {
    final supabase = ref.read(supabaseClientProvider);
    final res = await supabase.functions
        .invoke(
          'get-app-version-policy',
          body: {
            'platform': policy.platform,
            'channel': policy.releaseChannel,
            'include_download_url': true,
            if (_supportedAbis.isNotEmpty) 'supported_abis': _supportedAbis,
          },
        )
        .timeout(const Duration(seconds: 12));

    final data = res.data;
    if (data is Map && data['download_url'] is String) {
      final variant = data['resolved_variant'] is Map
          ? Map<String, dynamic>.from(data['resolved_variant'] as Map)
          : const <String, dynamic>{};
      return (
        url: data['download_url'] as String,
        sha256: variant['sha256']?.toString() ?? policy.sha256,
        sizeBytes: (variant['apk_size_bytes'] as num?)?.toInt() ?? policy.apkSizeBytes,
      );
    }
    throw Exception('Server did not return an APK download URL.');
  }

  Future<File> _downloadApk(
    String url,
    AppVersionPolicy policy, {
    int expectedTotalBytes = 0,
  }) async {
    final dir = await _getApkDirectory();
    await _cleanupCachedApks();

    final targetFile = File(
      '${dir.path}/salesapp-${policy.latestVersionName}-${policy.latestBuildNumber}.apk',
    );
    final tempFile = File('${targetFile.path}.part');
    if (await tempFile.exists()) {
      await tempFile.delete();
    }

    _downloadClient?.close();
    _downloadClient = http.Client();

    final request = http.Request('GET', Uri.parse(url));
    final response = await _downloadClient!
        .send(request)
        .timeout(const Duration(seconds: 30));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('Download failed with HTTP ${response.statusCode}');
    }

    final total = response.contentLength ??
        (expectedTotalBytes > 0 ? expectedTotalBytes : policy.apkSizeBytes);
    int received = 0;
    final sink = tempFile.openWrite();

    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        final progress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
        state = state.copyWith(
          downloadProgress: progress,
          downloadedBytes: received,
          totalBytes: total,
        );
      }
      await sink.flush();
      await sink.close();
      await tempFile.rename(targetFile.path);
      return targetFile;
    } catch (e) {
      await sink.close();
      if (await tempFile.exists()) {
        await tempFile.delete().catchError((_) => tempFile);
      }
      rethrow;
    }
  }

  Future<String> _computeFileSha256(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  Future<Directory> _getApkDirectory() async {
    final baseDir = await getApplicationSupportDirectory();
    final apkDir = Directory('${baseDir.path}/apk_updates');
    if (!await apkDir.exists()) {
      await apkDir.create(recursive: true);
    }
    return apkDir;
  }

  Future<void> _cleanupCachedApks() async {
    try {
      final dir = await _getApkDirectory();
      if (await dir.exists()) {
        await for (final entity in dir.list()) {
          if (entity is File) {
            await entity.delete().catchError((_) => entity);
          }
        }
      }
    } catch (_) {}
  }

  String _friendlyDownloadError(Object error) {
    final msg = error.toString().toLowerCase();
    if (msg.contains('no space') || msg.contains('enospc')) {
      return 'Insufficient device storage to download the update. Free up space and retry.';
    }
    if (msg.contains('socket') ||
        msg.contains('timed out') ||
        msg.contains('host lookup')) {
      return 'Network connection interrupted while downloading. Check your internet and retry.';
    }
    return 'Update download failed: $error';
  }

  Future<void> _recordEvent({
    required AppVersionPolicy policy,
    required int installedBuild,
    required String eventType,
    String? errorMessage,
  }) async {
    try {
      final supabase = ref.read(supabaseClientProvider);
      final userId = supabase.auth.currentUser?.id;
      await supabase.from('app_update_events').insert({
        if (policy.latestReleaseId != null) 'release_id': policy.latestReleaseId,
        if (userId != null) 'user_id': userId,
        'platform': policy.platform,
        'release_channel': policy.releaseChannel,
        'installed_build': installedBuild,
        'target_build': policy.latestBuildNumber,
        'event_type': eventType,
        if (errorMessage != null) 'error_message': errorMessage,
      });
    } catch (_) {
      // Telemetry must never block update flow
    }
  }
}
