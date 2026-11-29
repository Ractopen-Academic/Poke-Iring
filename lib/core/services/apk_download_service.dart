import 'package:flutter/services.dart';

import '../constants/app_version.dart';
import 'apk_launcher_stub.dart'
    if (dart.library.js_interop) 'apk_launcher_web.dart';

enum ApkInstallStatus {
  launchedInstaller,
  permissionRequired,
  openedBrowser,
  failed,
}

class ApkDownloadService {
  ApkDownloadService._();

  static final ApkDownloadService instance = ApkDownloadService._();

  String get directApkUrl => AppVersion.devApkDownloadUrl;
  String get releasePageUrl => AppVersion.devReleasePageUrl;
  List<AndroidApkTarget> get targets => AppVersion.apkTargets;

  /// Detects the device's Android SDK level and returns the matching APK target.
  Future<({AndroidApkTarget target, int? sdkInt})> detectDeviceTarget() async {
    final sdk = await platformGetAndroidSdkInt();
    if (sdk == null) {
      return (target: AppVersion.apkTargets[1], sdkInt: null);
    }
    if (sdk >= 35) {
      return (target: AppVersion.apkTargets[2], sdkInt: sdk);
    }
    if (sdk == 34) {
      return (target: AppVersion.apkTargets[1], sdkInt: sdk);
    }
    return (target: AppVersion.apkTargets[0], sdkInt: sdk);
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
