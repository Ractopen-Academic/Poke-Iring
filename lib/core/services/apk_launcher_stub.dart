import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

const MethodChannel _browserChannel = MethodChannel(
  'com.ryme.pokeiring/browser',
);

Future<bool> platformOpenExternalUrl(String url) async {
  try {
    final launched = await _browserChannel.invokeMethod<bool>('openUrl', {
      'url': url,
    });
    return launched == true;
  } catch (_) {
    return false;
  }
}

Future<int?> platformGetAndroidSdkInt() async {
  try {
    return await _browserChannel.invokeMethod<int>('getAndroidSdkInt');
  } catch (_) {
    return null;
  }
}

Future<String> platformDownloadAndInstallApk({
  required String url,
  required String fileName,
  void Function(double progress)? onProgress,
}) async {
  String? cacheDir;
  try {
    cacheDir = await _browserChannel.invokeMethod<String>('getApkCacheDir');
  } catch (_) {
    cacheDir = null;
  }
  if (cacheDir == null || cacheDir.isEmpty) {
    return 'unavailable';
  }

  // Clean up any stale cached APKs so storage does not accumulate.
  try {
    final dir = Directory(cacheDir);
    if (await dir.exists()) {
      await for (final entity in dir.list()) {
        if (entity is File && entity.path.endsWith('.apk')) {
          await entity.delete();
        }
      }
    }
  } catch (_) {}

  final filePath = '$cacheDir/$fileName';
  final file = File(filePath);
  final client = http.Client();
  IOSink? sink;
  try {
    final request = http.Request('GET', Uri.parse(url));
    final response = await client
        .send(request)
        .timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return 'error';
    }

    sink = file.openWrite();
    final totalBytes = response.contentLength ?? 0;
    var receivedBytes = 0;

    await for (final chunk in response.stream) {
      sink.add(chunk);
      receivedBytes += chunk.length;
      if (totalBytes > 0 && onProgress != null) {
        onProgress((receivedBytes / totalBytes).clamp(0.0, 1.0));
      }
    }

    await sink.flush();
    await sink.close();
    sink = null;

    if (receivedBytes <= 0 || (totalBytes > 0 && receivedBytes != totalBytes)) {
      if (await file.exists()) await file.delete();
      return 'error';
    }

    onProgress?.call(1.0);

    final res = await _browserChannel.invokeMethod<String>('installApk', {
      'filePath': filePath,
    });
    return res ?? 'error';
  } catch (_) {
    try {
      await sink?.close();
      sink = null;
      if (await file.exists()) await file.delete();
    } catch (_) {}
    return 'error';
  } finally {
    await sink?.close();
    client.close();
  }
}
