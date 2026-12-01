import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../constants/app_version.dart';
import 'apk_launcher_stub.dart'
    if (dart.library.js_interop) 'apk_launcher_web.dart';

enum ApkInstallStatus {
  launchedInstaller,
  permissionRequired,
  openedBrowser,
  failed,
}

class DevReleaseCheckResult {
  final bool isUpToDate;
  final String? latestCommitSha;
  final bool checkFailed;

  const DevReleaseCheckResult({
    required this.isUpToDate,
    this.latestCommitSha,
    this.checkFailed = false,
  });
}

class ApkDownloadService {
  ApkDownloadService._();

  static final ApkDownloadService instance = ApkDownloadService._();

  static const String _releaseApiUrl =
      'https://api.github.com/repos/Ractopen-Academic/Poke-Iring/releases/tags/dev-latest';

  String get directApkUrl => AppVersion.devApkDownloadUrl;
  String get releasePageUrl => AppVersion.devReleasePageUrl;
  List<AndroidApkTarget> get targets => AppVersion.apkTargets;

  /// Checks GitHub Releases `dev-latest` to see if the installed APK commit
  /// already matches the latest published CI build.
  Future<DevReleaseCheckResult> checkForDevReleaseUpdate() async {
    try {
      final response = await http
          .get(
            Uri.parse(_releaseApiUrl),
            headers: const {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 4));

      if (response.statusCode != 200) {
        return const DevReleaseCheckResult(
          isUpToDate: false,
          checkFailed: true,
        );
      }

      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic>) {
        return const DevReleaseCheckResult(
          isUpToDate: false,
          checkFailed: true,
        );
      }

      final body = data['body'] as String? ?? '';
      final match = RegExp(r'from commit ([0-9a-fA-F]{7,40})').firstMatch(body);
      final latestSha = match?.group(1)?.toLowerCase();
      final currentSha = AppVersion.buildCommitSha.trim().toLowerCase();

      if (latestSha != null &&
          currentSha.isNotEmpty &&
          (latestSha == currentSha ||
              latestSha.startsWith(currentSha) ||
              currentSha.startsWith(latestSha))) {
        return DevReleaseCheckResult(
          isUpToDate: true,
          latestCommitSha: latestSha,
        );
      }

      return DevReleaseCheckResult(
        isUpToDate: false,
        latestCommitSha: latestSha,
      );
    } catch (_) {
      return const DevReleaseCheckResult(isUpToDate: false, checkFailed: true);
    }
  }

  /// Detects the device's Android SDK level and returns the matching APK target.
  Future<({AndroidApkTarget target, int? sdkInt})> detectDeviceTarget() async {
    final sdk = await platformGetAndroidSdkInt();
    if (sdk == null) {
      return (target: AppVersion.defaultApkTarget, sdkInt: null);
    }
    if (sdk >= 35) {
      return (target: AppVersion.targetById('android15up'), sdkInt: sdk);
    }
    if (sdk == 34) {
      return (target: AppVersion.targetById('android14'), sdkInt: sdk);
    }
    if (sdk == 33) {
      return (target: AppVersion.targetById('android13'), sdkInt: sdk);
    }
    return (target: AppVersion.targetById('android12'), sdkInt: sdk);
  }

  /// Downloads the APK directly into the app cache and opens the Android
  /// package installer so the user can tap Install. Falls back to the system
  /// browser if native download/install is unavailable.
  Future<ApkInstallStatus> downloadAndInstallTargetApk(
    AndroidApkTarget target, {
    void Function(double progress)? onProgress,
  }) async {
    final status = await platformDownloadAndInstallApk(
      url: target.downloadUrl,
      fileName: 'pokeiring-${target.id}.apk',
      onProgress: onProgress,
    );

    if (status == 'launched') {
      return ApkInstallStatus.launchedInstaller;
    }
    if (status == 'permission_required') {
      return ApkInstallStatus.permissionRequired;
    }

    final opened = await downloadTargetApk(target);
    return opened ? ApkInstallStatus.openedBrowser : ApkInstallStatus.failed;
  }

  /// Attempts to open the direct APK download URL in the system browser (Android/Web).
  /// If no browser handler is available (e.g., headless test environment), copies the URL
  /// to the clipboard and returns false.
  Future<bool> downloadDevApk({String? customUrl}) async {
    final targetUrl = (customUrl != null && customUrl.trim().isNotEmpty)
        ? customUrl.trim()
        : directApkUrl;

    final opened = await platformOpenExternalUrl(targetUrl);
    if (!opened) {
      await copyDownloadLink(customUrl: targetUrl);
    }
    return opened;
  }

  Future<bool> downloadTargetApk(AndroidApkTarget target) {
    return downloadDevApk(customUrl: target.downloadUrl);
  }

  /// Copies the direct APK download link to the system clipboard.
  Future<void> copyDownloadLink({String? customUrl}) async {
    final targetUrl = (customUrl != null && customUrl.trim().isNotEmpty)
        ? customUrl.trim()
        : directApkUrl;
    try {
      await Clipboard.setData(ClipboardData(text: targetUrl));
    } catch (_) {}
  }

  Future<void> copyTargetLink(AndroidApkTarget target) {
    return copyDownloadLink(customUrl: target.downloadUrl);
  }
}
