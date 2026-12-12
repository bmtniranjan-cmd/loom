import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

enum UpdateType { none, optional, force }

class AppUpdateInfo {
  final UpdateType type;
  final String currentVersion;
  final String latestVersion;
  final String minSupportedVersion;
  final String apkUrl;
  final String releaseNotes;

  const AppUpdateInfo({
    required this.type,
    required this.currentVersion,
    required this.latestVersion,
    required this.minSupportedVersion,
    required this.apkUrl,
    required this.releaseNotes,
  });
}

class AppUpdateService {
  // ඔබේ version.json file එක host කර ඇති raw/public URL එක මෙතැනට දමන්න
  static const String _versionJsonUrl =
      'https://raw.githubusercontent.com/bmtniranjan-cmd/loom-releases/main/version.json';

  static const String _fallbackApkUrl =
      'https://github.com/bmtniranjan-cmd/loom-releases/releases/download/v1.0.0/app-release.apk';

  /// Semantic version සංසන්දනය:
  /// a < b නම් -1, a == b නම් 0, a > b නම් 1 return කරයි
  int compareVersions(String a, String b) {
    List<int> parseParts(String v) {
      final clean = v.trim().split('+').first;
      return clean
          .split('.')
          .map(
            (part) => int.tryParse(part.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0,
          )
          .toList();
    }

    final partsA = parseParts(a);
    final partsB = parseParts(b);
    final maxLen = partsA.length > partsB.length
        ? partsA.length
        : partsB.length;

    for (var i = 0; i < maxLen; i++) {
      final numA = i < partsA.length ? partsA[i] : 0;
      final numB = i < partsB.length ? partsB[i] : 0;
      if (numA < numB) return -1;
      if (numA > numB) return 1;
    }
    return 0;
  }

  Future<AppUpdateInfo?> checkForUpdate() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = packageInfo.version;

      final uri = Uri.parse(
        '$_versionJsonUrl?t=${DateTime.now().millisecondsSinceEpoch}',
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        return null;
      }

      final Map<String, dynamic> data =
          jsonDecode(response.body) as Map<String, dynamic>;

      final latestVersion = (data['latest_version'] ?? '').toString().trim();
      final minSupportedVersion =
          (data['min_supported_version'] ?? latestVersion).toString().trim();
      final apkUrl = (data['apk_url'] ?? _fallbackApkUrl).toString().trim();
      final releaseNotes =
          (data['release_notes'] ?? 'නව යාවත්කාලීනයක් ලබා ගත හැක.')
              .toString()
              .trim();

      if (latestVersion.isEmpty) return null;

      // 1. Force Update check
      if (minSupportedVersion.isNotEmpty &&
          compareVersions(currentVersion, minSupportedVersion) < 0) {
        return AppUpdateInfo(
          type: UpdateType.force,
          currentVersion: currentVersion,
          latestVersion: latestVersion,
          minSupportedVersion: minSupportedVersion,
          apkUrl: apkUrl,
          releaseNotes: releaseNotes,
        );
      }

      // 2. Optional Update check
      if (compareVersions(currentVersion, latestVersion) < 0) {
        return AppUpdateInfo(
          type: UpdateType.optional,
          currentVersion: currentVersion,
          latestVersion: latestVersion,
          minSupportedVersion: minSupportedVersion,
          apkUrl: apkUrl,
          releaseNotes: releaseNotes,
        );
      }

      return null;
    } catch (e) {
      debugPrint('Update check skipped/failed: $e');
      return null;
    }
  }

  Future<void> launchApkDownload(BuildContext context, String apkUrl) async {
    final cleanUrl = apkUrl.trim();
    final uri = Uri.tryParse(cleanUrl);

    if (uri == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invalid APK download URL.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);

    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open download link.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> showUpdateDialogIfNeeded(BuildContext context) async {
    final info = await checkForUpdate();
    if (info == null || !context.mounted) return;

    final isForce = info.type == UpdateType.force;

    await showDialog<void>(
      context: context,
      barrierDismissible: !isForce,
      builder: (dialogContext) {
        return PopScope(
          canPop: !isForce,
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Icon(
                  isForce ? Icons.system_update_alt : Icons.new_releases,
                  color: isForce ? Colors.red.shade700 : Colors.green,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isForce ? 'Update Required' : 'Update Available',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isForce
                        ? 'මෙම ඇප් එක දිගටම භාවිතා කිරීමට අනිවාර්යයෙන්ම නව version එකට update කරන්න.'
                        : 'ඇප් එකේ නව version එකක් දැන් ලබා ගත හැක.',
                    style: const TextStyle(fontSize: 14),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Current Version: v${info.currentVersion}'),
                        Text(
                          'Latest Version: v${info.latestVersion}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  if (info.releaseNotes.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Release Notes:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      info.releaseNotes,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade800,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              if (!isForce)
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Later'),
                ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isForce ? Colors.red.shade700 : Colors.green,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  await launchApkDownload(context, info.apkUrl);
                },
                icon: const Icon(Icons.download, size: 18),
                label: const Text('Update Now'),
              ),
            ],
          ),
        );
      },
    );
  }
}
