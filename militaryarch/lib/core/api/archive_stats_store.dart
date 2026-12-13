import 'dart:convert';

import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/services/services.dart';

/// بيانات شريحة فرع محفوظة محلياً
class ArchiveBranchSliceData {
  const ArchiveBranchSliceData({
    required this.label,
    required this.value,
    this.colorValue,
  });

  final String label;
  final int value;
  final int? colorValue;

  Map<String, dynamic> toJson() => {
        'label': label,
        'value': value,
        'colorValue': colorValue,
      };

  factory ArchiveBranchSliceData.fromJson(Map<String, dynamic> json) {
    return ArchiveBranchSliceData(
      label: json['label']?.toString() ?? '',
      value: (json['value'] as num?)?.toInt() ?? 0,
      colorValue: (json['colorValue'] as num?)?.toInt(),
    );
  }
}

/// لقطة من إحصائيات الأرشيف لآخر وضع ظهر في الوضع المتصل.
class ArchiveStatsSnapshot {
  const ArchiveStatsSnapshot({
    required this.taklefCount,
    required this.taklefOpened,
    required this.taklefNotOpened,
    required this.unitSaderArchiveCount,
    required this.unitAllWaredCount,
    required this.personalWaredCount,
    required this.personalSaderCount,
    required this.waredRecentCount,
    required this.saderRecentCount,
    required this.workedByBranch,
    required this.pendingByBranch,
    required this.savedAt,
  });

  final int taklefCount;
  final int taklefOpened;
  final int taklefNotOpened;
  final int unitSaderArchiveCount;
  final int unitAllWaredCount;
  final int personalWaredCount;
  final int personalSaderCount;
  final int waredRecentCount;
  final int saderRecentCount;
  final List<ArchiveBranchSliceData> workedByBranch;
  final List<ArchiveBranchSliceData> pendingByBranch;
  final DateTime savedAt;

  Map<String, dynamic> toJson() => {
        'taklefCount': taklefCount,
        'taklefOpened': taklefOpened,
        'taklefNotOpened': taklefNotOpened,
        'unitSaderArchiveCount': unitSaderArchiveCount,
        'unitAllWaredCount': unitAllWaredCount,
        'personalWaredCount': personalWaredCount,
        'personalSaderCount': personalSaderCount,
        'waredRecentCount': waredRecentCount,
        'saderRecentCount': saderRecentCount,
        'workedByBranch': [for (final s in workedByBranch) s.toJson()],
        'pendingByBranch': [for (final s in pendingByBranch) s.toJson()],
        'savedAt': savedAt.toIso8601String(),
      };

  factory ArchiveStatsSnapshot.fromJson(Map<String, dynamic> json) {
    return ArchiveStatsSnapshot(
      taklefCount: (json['taklefCount'] as num?)?.toInt() ?? 0,
      taklefOpened: (json['taklefOpened'] as num?)?.toInt() ?? 0,
      taklefNotOpened: (json['taklefNotOpened'] as num?)?.toInt() ?? 0,
      unitSaderArchiveCount:
          (json['unitSaderArchiveCount'] as num?)?.toInt() ?? 0,
      unitAllWaredCount: (json['unitAllWaredCount'] as num?)?.toInt() ?? 0,
      personalWaredCount: (json['personalWaredCount'] as num?)?.toInt() ?? 0,
      personalSaderCount: (json['personalSaderCount'] as num?)?.toInt() ?? 0,
      waredRecentCount: (json['waredRecentCount'] as num?)?.toInt() ?? 0,
      saderRecentCount: (json['saderRecentCount'] as num?)?.toInt() ?? 0,
      workedByBranch: [
        if (json['workedByBranch'] is List)
          for (final item in json['workedByBranch'])
            if (item is Map)
              ArchiveBranchSliceData.fromJson(
                Map<String, dynamic>.from(item),
              ),
      ],
      pendingByBranch: [
        if (json['pendingByBranch'] is List)
          for (final item in json['pendingByBranch'])
            if (item is Map)
              ArchiveBranchSliceData.fromJson(
                Map<String, dynamic>.from(item),
              ),
      ],
      savedAt:
          DateTime.tryParse(json['savedAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

/// حفظ واسترجاع آخر وضع ناجح لإحصائيات الأرشيف للعمل أوفلاين.
class ArchiveStatsStore {
  ArchiveStatsStore._();

  static const _prefsKey = 'archive_stats_cache_v1';

  static Future<ArchiveStatsSnapshot?> load(String key) async {
    final k = key.trim().isEmpty ? 'default' : key.trim();
    if (!Get.isRegistered<MyServices>()) return null;
    final prefs = Get.find<MyServices>().sharedPreferences;
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final bucket = decoded[k] ?? decoded['default'];
      if (bucket is! Map) return null;
      return ArchiveStatsSnapshot.fromJson(Map<String, dynamic>.from(bucket));
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String key, ArchiveStatsSnapshot snapshot) async {
    final k = key.trim().isEmpty ? 'default' : key.trim();
    if (!Get.isRegistered<MyServices>()) return;
    final prefs = Get.find<MyServices>().sharedPreferences;
    Map<String, dynamic> all = {};
    final raw = prefs.getString(_prefsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) all = Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    final json = snapshot.toJson();
    all[k] = json;
    all['default'] = json;
    await prefs.setString(_prefsKey, jsonEncode(all));
  }
}
