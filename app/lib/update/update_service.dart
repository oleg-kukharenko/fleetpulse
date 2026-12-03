import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../gen/config.dart';

/// The latest APK on the server (version.json, as in telemetry_poc).
class AppRelease {
  const AppRelease({
    required this.version,
    required this.build,
    required this.sha256,
    required this.apkUrl,
    this.sizeMb = 0,
    this.releaseNotes = '',
  });

  factory AppRelease.fromJson(Map<String, dynamic> j) => AppRelease(
    version: j['version'] as String,
    build: (j['build'] as num).toInt(),
    sha256: j['sha256'] as String,
    apkUrl: j['apk_url'] as String,
    sizeMb: (j['size_mb'] as num? ?? 0).toDouble(),
    releaseNotes: j['release_notes'] as String? ?? '',
  );

  final String version;
  final int build;
  final String sha256;
  final String apkUrl; // absolute, or a path on the API server
  final double sizeMb;
  final String releaseNotes;
}

/// Self-update outside Google Play: compare build numbers, download the APK,
/// verify its SHA-256, hand it to the system installer.
class UpdateService {
  UpdateService(this.client);
  final http.Client client;

  static Future<int> currentBuild() async => int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 0;

  /// The release if newer than this app (else null), and what the check found
  /// in words for the driver: up to date, no release yet, server unreachable.
  Future<(AppRelease?, String)> check(String baseUrl) async {
    if (baseUrl.isEmpty) return (null, 'No server set');
    try {
      final r = await client.get(Uri.parse(baseUrl + gateway.api.appVersionPath));
      if (r.statusCode == 404) return (null, 'No app release on the server yet');
      if (r.statusCode != 200) return (null, 'Update check failed: HTTP ${r.statusCode}');
      final release = AppRelease.fromJson(jsonDecode(r.body) as Map<String, dynamic>);
      final mine = await currentBuild();
      if (release.build > mine) return (release, 'Update ${release.version} (build ${release.build}) available');
      return (null, 'Up to date: build $mine is the latest');
    } on Exception catch (e) {
      return (null, 'Server unreachable: $e');
    }
  }

  /// Download with progress (0..1) and verify the checksum; returns the file.
  Future<File> download(String baseUrl, AppRelease r, void Function(double) onProgress) async {
    final uri = Uri.parse(r.apkUrl.startsWith('http') ? r.apkUrl : baseUrl + r.apkUrl);
    final resp = await client.send(http.Request('GET', uri));
    if (resp.statusCode != 200) throw HttpException('APK download: HTTP ${resp.statusCode}', uri: uri);
    final file = File('${(await getTemporaryDirectory()).path}/fleetpulse-${r.build}.apk');
    final sink = file.openWrite();
    final total = resp.contentLength ?? 0;
    var received = 0;
    await for (final chunk in resp.stream) {
      sink.add(chunk);
      received += chunk.length;
      if (total > 0) onProgress(received / total);
    }
    await sink.close();
    final digest = (await sha256.bind(file.openRead()).first).toString();
    if (digest != r.sha256.toLowerCase()) {
      await file.delete();
      throw const FormatException('APK checksum does not match version.json');
    }
    return file;
  }

  /// Opens the system installer; Android asks once to allow installs from this app.
  static Future<bool> install(File apk) async {
    final result = await OpenFilex.open(apk.path, type: 'application/vnd.android.package-archive');
    return result.type == ResultType.done;
  }
}
