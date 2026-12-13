import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/statistics_ads_rail.dart';
import 'package:path_provider/path_provider.dart';

/// مخزن وإدارة الإعلانات النشطة القادمة من الـ API وتخزينها محلياً لدعم وضع عدم الاتصال.
class ActiveAdsStore {
  ActiveAdsStore._();

  static const String _prefsMetadataKey = 'active_ads_metadata_cache_v1';
  static const String _prefsFingerprintKey = 'active_ads_fingerprint_cache_v1';

  static String? _currentAdsFingerprint;

  /// قائمة الإعلانات النشطة التفاعلية
  static final RxList<StatisticsAd> activeAds = <StatisticsAd>[].obs;

  /// حالة جاري التحميل
  static final RxBool isLoading = true.obs;

  /// هل تم إكمال محاولة التحميل الأولى؟
  static final RxBool hasLoadedOnce = false.obs;

  /// هل تتوفر إعلانات ديناميكية حالياً؟
  static bool get hasDynamicAds => activeAds.isNotEmpty;

  /// الإعلانات الحالية (الإعلانات النشطة الحقيقية فقط)
  static List<StatisticsAd> get currentAds => activeAds;

  /// تهيئة وتحميل الإعلانات المحفوظة مسبقاً من الكاش عند إقلاع التطبيق
  static Future<void> initFromCache() async {
    try {
      if (!Get.isRegistered<MyServices>()) return;
      final prefs = Get.find<MyServices>().sharedPreferences;
      _currentAdsFingerprint = prefs.getString(_prefsFingerprintKey);
      final rawMeta = prefs.getString(_prefsMetadataKey);
      if (rawMeta == null || rawMeta.isEmpty) return;

      final decoded = jsonDecode(rawMeta);
      if (decoded is! List) return;

      final loadedAds = <StatisticsAd>[];

      for (final adMap in decoded) {
        if (adMap is! Map) continue;
        final id = (adMap['id'] as num?)?.toInt() ?? 0;
        final duration = (adMap['duration'] as num?)?.toInt() ?? 3;
        final slidesList = (adMap['slides'] as List?) ?? [];
        final slides = <StatisticsAdSlide>[];

        for (final s in slidesList) {
          if (s is! Map) continue;
          final title = (s['title'] ?? '').toString();
          final subtitle = (s['subtitle'] ?? '').toString();
          final imagePath = s['imagePath']?.toString();
          final videoPath = s['videoPath']?.toString();
          final sDuration = (s['duration'] as num?)?.toInt() ?? duration;

          // التحقق من بقاء الملف على القرص
          if (imagePath != null && imagePath.isNotEmpty) {
            final f = File(imagePath);
            if (f.existsSync() && f.lengthSync() > 0) {
              slides.add(StatisticsAdSlide(
                title: title,
                subtitle: subtitle,
                imagePath: imagePath,
                durationSeconds: sDuration,
              ));
            }
          } else if (videoPath != null && videoPath.isNotEmpty) {
            final f = File(videoPath);
            if (f.existsSync() && f.lengthSync() > 0) {
              slides.add(StatisticsAdSlide(
                title: title,
                subtitle: subtitle,
                videoPath: videoPath,
                durationSeconds: sDuration,
              ));
            }
          }
        }

        if (slides.isNotEmpty) {
          loadedAds.add(StatisticsAd(
            id: id,
            slides: slides,
            tag: 'ad_$id',
            durationSeconds: duration,
          ));
        }
      }

      if (loadedAds.isNotEmpty) {
        activeAds.assignAll(loadedAds);
        hasLoadedOnce.value = true;
        isLoading.value = false;
      }
    } catch (_) {}
  }

  /// إنشاء بصمة فريدة للإعلانات للتحقق إن كانت مطابقة للإعلانات المعروضة مسبقاً
  static String _generateFingerprint(dynamic rawData) {
    if (rawData is! List || rawData.isEmpty) return '';
    final buffer = StringBuffer();
    for (var a = 0; a < rawData.length; a++) {
      final ad = rawData[a];
      if (ad is! Map) continue;
      final id = ad['Id'] ?? a;
      final title = (ad['Title'] ?? '').toString().trim();
      final content = (ad['Content'] ?? '').toString().trim();
      final duration = ad['Duration'] ?? '';
      final media = (ad['MediaFiles'] as List?) ?? [];
      buffer.write('[$id:$title:$content:$duration:');
      for (final m in media) {
        if (m is! Map) continue;
        final fn = (m['FileName'] ?? '').toString().trim();
        final mt = (m['MediaType'] ?? '').toString().trim();
        final b64 = (m['Base64Data'] ?? m['DataUrl'] ?? '').toString().trim();
        buffer.write('$fn,$mt,${b64.length};');
      }
      buffer.write(']');
    }
    return buffer.toString();
  }

  /// معالجة استجابة الـ API وتخزين ملفات الميديا وتحديث القائمة فقط إن تغيّرت
  static Future<void> saveAndApplyAds(dynamic rawData) async {
    if (rawData is String) {
      try {
        rawData = jsonDecode(rawData);
      } catch (e) {
        debugPrint('[ADS] فشل jsonDecode للاستجابة: $e');
      }
    }
    var unwrapDepth = 0;
    while (rawData is Map && unwrapDepth < 4) {
      unwrapDepth++;
      final next = rawData['data'] ??
          rawData['Data'] ??
          rawData['ads'] ??
          rawData['Ads'] ??
          rawData['ADS'] ??
          rawData['Wareddocs'] ??
          rawData['result'] ??
          rawData['ActiveAds'] ??
          rawData['ACTIVEADS'] ??
          rawData['items'];
      if (next == null) {
        debugPrint('[ADS] استجابة Map بدون مفتاح قائمة معروف: keys=${rawData.keys.toList()}');
        break;
      }
      rawData = next;
    }

    if (rawData is! List) {
      debugPrint('[ADS] الاستجابة ليست List بعد التفكيك: type=${rawData.runtimeType}');
      return;
    }

    debugPrint('[ADS] عدد الإعلانات الراجعة من السيرفر: ${rawData.length}');

    if (rawData.isEmpty) {
      if (activeAds.isNotEmpty) {
        await clearCache();
      }
      return;
    }

    final newFingerprint = _generateFingerprint(rawData);
    if (activeAds.isNotEmpty &&
        _currentAdsFingerprint != null &&
        _currentAdsFingerprint == newFingerprint) {
      debugPrint('[ADS] نفس البصمة السابقة (${activeAds.length} إعلان) — لا تغيير');
      return;
    }

    isLoading.value = true;
    try {
      Directory? cacheDir;
      try {
        final docDir = await getApplicationDocumentsDirectory();
        cacheDir = Directory('${docDir.path}/ads_cache');
      } catch (_) {
        cacheDir = Directory('${Directory.systemTemp.path}/military_ads_cache');
      }

      if (!cacheDir.existsSync()) {
        await cacheDir.create(recursive: true);
      }

      final parsedAds = <StatisticsAd>[];
      final metaToSave = <Map<String, dynamic>>[];

      for (var a = 0; a < rawData.length; a++) {
        final adRaw = rawData[a];
        if (adRaw is! Map) continue;

        final id = (adRaw['Id'] as num?)?.toInt() ?? (a + 1);
        final title = (adRaw['Title'] ?? '').toString().trim();
        final content = (adRaw['Content'] ?? '').toString().trim();
        final duration = (adRaw['Duration'] as num?)?.toInt() ?? 3;
        final mediaFiles = (adRaw['MediaFiles'] as List?) ?? [];

        final slides = <StatisticsAdSlide>[];
        final savedSlidesMeta = <Map<String, dynamic>>[];

        for (var m = 0; m < mediaFiles.length; m++) {
          final media = mediaFiles[m];
          if (media is! Map) continue;

          final fileName =
              (media['FileName'] ?? 'media_${id}_$m').toString().trim();
          final mediaType =
              (media['MediaType'] ?? 'image').toString().trim().toLowerCase();

          String base64Str = (media['Base64Data'] ?? '').toString().trim();
          if (base64Str.isEmpty) {
            final dataUrl = (media['DataUrl'] ?? '').toString().trim();
            if (dataUrl.contains(',')) {
              base64Str = dataUrl.split(',').last;
            }
          }

          if (base64Str.isEmpty) continue;

          // تنظيف نص Base64
          base64Str = base64Str.replaceAll(RegExp(r'\s+'), '');

          // اسم ملف آمن
          final safeName = fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
          final targetFile = File('${cacheDir.path}/ad_${id}_$safeName');

          // حفظ الملف على القرص إن لم يكن موجوداً
          if (!targetFile.existsSync() || targetFile.lengthSync() == 0) {
            try {
              final bytes = base64Decode(base64Str);
              await targetFile.writeAsBytes(bytes, flush: true);
            } catch (_) {
              continue;
            }
          }

          if (targetFile.existsSync() && targetFile.lengthSync() > 0) {
            final isVideo = mediaType == 'video' ||
                safeName.toLowerCase().endsWith('.mp4');

            if (isVideo) {
              slides.add(StatisticsAdSlide(
                title: title,
                subtitle: content,
                videoPath: targetFile.path,
                durationSeconds: duration,
              ));
              savedSlidesMeta.add({
                'title': title,
                'subtitle': content,
                'videoPath': targetFile.path,
                'duration': duration,
              });
            } else {
              slides.add(StatisticsAdSlide(
                title: title,
                subtitle: content,
                imagePath: targetFile.path,
                durationSeconds: duration,
              ));
              savedSlidesMeta.add({
                'title': title,
                'subtitle': content,
                'imagePath': targetFile.path,
                'duration': duration,
              });
            }
          }
        }

        if (slides.isNotEmpty) {
          parsedAds.add(StatisticsAd(
            id: id,
            slides: slides,
            tag: 'ad_$id',
            durationSeconds: duration,
          ));
          metaToSave.add({
            'id': id,
            'duration': duration,
            'slides': savedSlidesMeta,
          });
        }
      }

      debugPrint('[ADS] تم تجهيز ${parsedAds.length} إعلان للعرض');
      if (parsedAds.isNotEmpty) {
        _currentAdsFingerprint = newFingerprint;
        activeAds.assignAll(parsedAds);

        // حفظ الميتاداتا في SharedPreferences
        if (Get.isRegistered<MyServices>()) {
          try {
            final prefs = Get.find<MyServices>().sharedPreferences;
            await prefs.setString(_prefsMetadataKey, jsonEncode(metaToSave));
            await prefs.setString(_prefsFingerprintKey, newFingerprint);
          } catch (e) {
            debugPrint('[ADS] فشل حفظ كاش الإعلانات: $e');
          }
        }
      }
    } catch (e) {
      debugPrint('[ADS] ❌ خطأ في saveAndApplyAds: $e');
    } finally {
      isLoading.value = false;
      hasLoadedOnce.value = true;
    }
  }

  /// مسح الكاش
  static Future<void> clearCache() async {
    activeAds.clear();
    _currentAdsFingerprint = null;
    hasLoadedOnce.value = true;
    if (Get.isRegistered<MyServices>()) {
      final prefs = Get.find<MyServices>().sharedPreferences;
      await prefs.remove(_prefsMetadataKey);
      await prefs.remove(_prefsFingerprintKey);
    }
  }
}
