// lib/features/app_updates/models/app_update_models.dart

class ApkAbiVariant {
  final String apkStoragePath;
  final int apkSizeBytes;
  final String sha256;

  const ApkAbiVariant({
    required this.apkStoragePath,
    required this.apkSizeBytes,
    required this.sha256,
  });

  factory ApkAbiVariant.fromJson(Map<String, dynamic> json) {
    return ApkAbiVariant(
      apkStoragePath: json['apk_storage_path']?.toString() ?? '',
      apkSizeBytes: (json['apk_size_bytes'] as num?)?.toInt() ?? 0,
      sha256: json['sha256']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'apk_storage_path': apkStoragePath,
        'apk_size_bytes': apkSizeBytes,
        'sha256': sha256,
      };
}

class AppVersionPolicy {
  final String id;
  final String platform;
  final String releaseChannel;
  final String? latestReleaseId;
  final String latestVersionName;
  final int latestBuildNumber;
  final int minSupportedBuild;
  final String apkStoragePath;
  final int apkSizeBytes;
  final String sha256;
  final Map<String, ApkAbiVariant> abiVariants;
  final String releaseTitle;
  final String? releaseNotes;
  final DateTime updatedAt;

  const AppVersionPolicy({
    required this.id,
    required this.platform,
    required this.releaseChannel,
    this.latestReleaseId,
    required this.latestVersionName,
    required this.latestBuildNumber,
    required this.minSupportedBuild,
    required this.apkStoragePath,
    required this.apkSizeBytes,
    required this.sha256,
    this.abiVariants = const {},
    required this.releaseTitle,
    this.releaseNotes,
    required this.updatedAt,
  });

  factory AppVersionPolicy.fromJson(Map<String, dynamic> json) {
    return AppVersionPolicy(
      id: json['id']?.toString() ?? '',
      platform: json['platform']?.toString() ?? 'android',
      releaseChannel: json['release_channel']?.toString() ?? 'production',
      latestReleaseId: json['latest_release_id']?.toString(),
      latestVersionName: json['latest_version_name']?.toString() ?? '1.0.0',
      latestBuildNumber: (json['latest_build_number'] as num?)?.toInt() ?? 1,
      minSupportedBuild: (json['min_supported_build'] as num?)?.toInt() ?? 1,
      apkStoragePath: json['apk_storage_path']?.toString() ?? '',
      apkSizeBytes: (json['apk_size_bytes'] as num?)?.toInt() ?? 0,
      sha256: json['sha256']?.toString() ?? '',
      abiVariants: _parseAbiVariants(json['abi_variants']),
      releaseTitle: json['release_title']?.toString() ?? 'App Update',
      releaseNotes: json['release_notes']?.toString(),
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  static Map<String, ApkAbiVariant> _parseAbiVariants(dynamic raw) {
    if (raw is! Map) return const {};
    final result = <String, ApkAbiVariant>{};
    raw.forEach((key, value) {
      if (value is Map) {
        final variant = ApkAbiVariant.fromJson(Map<String, dynamic>.from(value));
        if (variant.apkStoragePath.isNotEmpty) {
          result[key.toString()] = variant;
        }
      }
    });
    return result;
  }

  ApkAbiVariant resolveVariant(List<String> supportedAbis) {
    for (final abi in supportedAbis) {
      final match = abiVariants[abi];
      if (match != null && match.apkStoragePath.isNotEmpty) {
        return match;
      }
    }
    return abiVariants['universal'] ??
        abiVariants['arm64-v8a'] ??
        ApkAbiVariant(
          apkStoragePath: apkStoragePath,
          apkSizeBytes: apkSizeBytes,
          sha256: sha256,
        );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'platform': platform,
        'release_channel': releaseChannel,
        'latest_release_id': latestReleaseId,
        'latest_version_name': latestVersionName,
        'latest_build_number': latestBuildNumber,
        'min_supported_build': minSupportedBuild,
        'apk_storage_path': apkStoragePath,
        'apk_size_bytes': apkSizeBytes,
        'sha256': sha256,
        'abi_variants': abiVariants.map((k, v) => MapEntry(k, v.toJson())),
        'release_title': releaseTitle,
        'release_notes': releaseNotes,
        'updated_at': updatedAt.toIso8601String(),
      };

  String get formattedSize {
    if (apkSizeBytes <= 0) return 'Unknown size';
    final mb = apkSizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }
}

class AppReleaseRecord {
  final String id;
  final String platform;
  final String releaseChannel;
  final String versionName;
  final int buildNumber;
  final int minSupportedBuild;
  final String releaseTitle;
  final String? releaseNotes;
  final String apkStoragePath;
  final int apkSizeBytes;
  final String sha256;
  final bool isMandatory;
  final bool sendPushNotification;
  final String status;
  final DateTime createdAt;
  final DateTime? publishedAt;

  const AppReleaseRecord({
    required this.id,
    required this.platform,
    required this.releaseChannel,
    required this.versionName,
    required this.buildNumber,
    required this.minSupportedBuild,
    required this.releaseTitle,
    this.releaseNotes,
    required this.apkStoragePath,
    required this.apkSizeBytes,
    required this.sha256,
    required this.isMandatory,
    required this.sendPushNotification,
    required this.status,
    required this.createdAt,
    this.publishedAt,
  });

  factory AppReleaseRecord.fromJson(Map<String, dynamic> json) {
    return AppReleaseRecord(
      id: json['id']?.toString() ?? '',
      platform: json['platform']?.toString() ?? 'android',
      releaseChannel: json['release_channel']?.toString() ?? 'production',
      versionName: json['version_name']?.toString() ?? '',
      buildNumber: (json['build_number'] as num?)?.toInt() ?? 1,
      minSupportedBuild: (json['min_supported_build'] as num?)?.toInt() ?? 1,
      releaseTitle: json['release_title']?.toString() ?? '',
      releaseNotes: json['release_notes']?.toString(),
      apkStoragePath: json['apk_storage_path']?.toString() ?? '',
      apkSizeBytes: (json['apk_size_bytes'] as num?)?.toInt() ?? 0,
      sha256: json['sha256']?.toString() ?? '',
      isMandatory: json['is_mandatory'] == true,
      sendPushNotification: json['send_push_notification'] != false,
      status: json['status']?.toString() ?? 'draft',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      publishedAt: json['published_at'] != null
          ? DateTime.tryParse(json['published_at'].toString())
          : null,
    );
  }
}

enum UpdateGateStatus {
  loading,
  current,
  optionalUpdate,
  mandatoryUpdate,
  downloading,
  verifying,
  permissionRequired,
  readyToInstall,
  installing,
  failed,
  unavailable,
}

class AppUpdateState {
  final UpdateGateStatus status;
  final String installedVersion;
  final int installedBuild;
  final AppVersionPolicy? policy;
  final double downloadProgress;
  final int downloadedBytes;
  final int totalBytes;
  final String? downloadedApkPath;
  final String? errorMessage;
  final bool optionalDismissed;
  final bool isMandatoryFlow;

  const AppUpdateState({
    this.status = UpdateGateStatus.loading,
    this.installedVersion = '',
    this.installedBuild = 0,
    this.policy,
    this.downloadProgress = 0.0,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.downloadedApkPath,
    this.errorMessage,
    this.optionalDismissed = false,
    this.isMandatoryFlow = false,
  });

  bool get isMandatoryBlocking {
    if (status == UpdateGateStatus.mandatoryUpdate ||
        status == UpdateGateStatus.unavailable) {
      return true;
    }
    if (isMandatoryFlow &&
        (status == UpdateGateStatus.downloading ||
            status == UpdateGateStatus.verifying ||
            status == UpdateGateStatus.permissionRequired ||
            status == UpdateGateStatus.readyToInstall ||
            status == UpdateGateStatus.installing ||
            status == UpdateGateStatus.failed)) {
      return true;
    }
    return false;
  }

  AppUpdateState copyWith({
    UpdateGateStatus? status,
    String? installedVersion,
    int? installedBuild,
    AppVersionPolicy? policy,
    double? downloadProgress,
    int? downloadedBytes,
    int? totalBytes,
    String? downloadedApkPath,
    String? errorMessage,
    bool clearError = false,
    bool? optionalDismissed,
    bool? isMandatoryFlow,
  }) {
    return AppUpdateState(
      status: status ?? this.status,
      installedVersion: installedVersion ?? this.installedVersion,
      installedBuild: installedBuild ?? this.installedBuild,
      policy: policy ?? this.policy,
      downloadProgress: downloadProgress ?? this.downloadProgress,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      downloadedApkPath: downloadedApkPath ?? this.downloadedApkPath,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      optionalDismissed: optionalDismissed ?? this.optionalDismissed,
      isMandatoryFlow: isMandatoryFlow ?? this.isMandatoryFlow,
    );
  }
}
