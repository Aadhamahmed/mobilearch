import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';
import 'package:newmsdcarcheive/core/api/i_api_service.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/core/utils/signature_date_overlay.dart';
import 'package:newmsdcarcheive/model/signature_model.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';

class ImportSignaturesController extends GetxController {
  final RxMap<String, Signature> signatureMap = <String, Signature>{}.obs;
  final SqlDb db = SqlDb();
  final ConnectionService _conn = Get.find<ConnectionService>();
  final MyServices _services = Get.find<MyServices>();

  final RxBool isSaving = false.obs;
  final RxBool isSaveComplete = false.obs;
  final RxList<Signature> existingSignatures = <Signature>[].obs;
  final RxBool hasAnySignature = false.obs;
  final RxBool hasChanges = false.obs;
  final RxBool isGrey = false.obs;

  // Separate tracking for wared and sader signatures
  final Rx<Signature?> lastChosenSignatureWared = Rx<Signature?>(null);
  final Rx<Signature?> lastChosenSignatureSader = Rx<Signature?>(null);

  @override
  void onInit() {
    super.onInit();
    loadExistingSignatures();
  }

  /// تحميل التوقيعات — من API لو في نت، أو من SQLite لو Offline
  Future<void> loadExistingSignatures() async {
    try {
      // Server signatures disabled — load local SQLite only.
      // if (_conn.currentMode.value != AppMode.offline) {
      //   await _loadSignaturesFromApi();
      // } else {
      //   await _loadSignaturesFromDb();
      // }
      await _loadSignaturesFromDb();
    } catch (e) {
      await _loadSignaturesFromDb();
    }
  }

  // ── تحميل التوقيعات من API ────────────────────────────────────
  Future<void> _loadSignaturesFromApi() async {
    final token = _services.sharedPreferences.getString('token') ?? '';
    final api = Get.find<IApiService>();

    final context = _readSignatureApiContext();
    if (context != null) {
      final imgResult = await api.getSignatureImages(
        token,
        nationalId: context['nationalId']!,
        unitCode: context['unitCode']!,
      );

      var loaded = false;
      if (imgResult.isSuccess && imgResult.data != null) {
        loaded = await _saveSignatureImagesFromApi(imgResult.data!);
      }

      if (loaded) {
        await _loadSignaturesFromDb();
        return;
      }
    }

    await _loadSignaturesFromDefinitionApi(token, api);
  }

  Map<String, String>? _readSignatureApiContext() {
    try {
      final loginUserJson =
          _services.sharedPreferences.getString('login_user');
      if (loginUserJson == null || loginUserJson.isEmpty) return null;

      final loginUser =
          Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
      final nationalId = RealApiMapper.normalizeNumericId(loginUser['nid']);
      var unitCode =
          RealApiMapper.normalizeNumericId(loginUser['calc_tnz_unit_code']);
      if (unitCode.isEmpty) {
        unitCode = RealApiMapper.normalizeNumericId(loginUser['hia_unit_code']);
      }
      if (unitCode.isEmpty) {
        unitCode =
            RealApiMapper.normalizeNumericId(loginUser['sader_unit_code']);
      }

      if (nationalId.isEmpty || unitCode.isEmpty) return null;
      return {'nationalId': nationalId, 'unitCode': unitCode};
    } catch (_) {
      return null;
    }
  }

  Future<bool> _saveSignatureImagesFromApi(
    List<Map<String, String>> items,
  ) async {
    if (items.isEmpty) return false;

    var savedAny = false;
    final dir = await getApplicationDocumentsDirectory();

    for (final item in items) {
      final fileName = item['fileName'] ?? '';
      if (fileName.isEmpty || _shouldSkipSignatureFile(fileName)) continue;

      final bytes =
          RealApiMapper.decodeBase64Payload(item['base64Data'] ?? '');
      if (bytes == null || bytes.isEmpty) continue;

      final sigName = _signatureNameFromFileName(fileName);
      final color = _signatureColorFromFileName(fileName);
      final safeFileName = fileName.replaceAll(RegExp(r'[^\w.\-]+'), '_');
      final filePath = '${dir.path}/signature_$safeFileName';
      await File(filePath).writeAsBytes(bytes);

      final safeN = sigName.replaceAll("'", "''");
      final existing =
          await db.readData("SELECT * FROM signatures WHERE name = '$safeN'");
      if (existing.isEmpty) {
        await db.insertData(
          "INSERT INTO signatures (name, signature_path, color, last_used, origin) "
          "VALUES ('$safeN', '$filePath', '$color', NULL, '${Signature.originServer}')",
        );
      } else {
        await db.updateData(
          "UPDATE signatures SET signature_path = '$filePath', color = '$color', "
          "origin = '${Signature.originServer}' "
          "WHERE name = '$safeN'",
        );
      }
      savedAny = true;
    }

    return savedAny;
  }

  bool _shouldSkipSignatureFile(String fileName) {
    final lower = fileName.toLowerCase();
    return lower == 'thumbs.db' || lower.endsWith('.db');
  }

  String _signatureNameFromFileName(String fileName) {
    final base =
        fileName.contains('.') ? fileName.substring(0, fileName.lastIndexOf('.')) : fileName;
    switch (base.toUpperCase()) {
      case 'BLACK':
        return 'توقيع أسود';
      case 'BLUE':
        return 'توقيع أزرق';
      case 'RED':
        return 'توقيع أحمر';
      case 'GREEN':
        return 'توقيع أخضر';
      default:
        return base;
    }
  }

  String _signatureColorFromFileName(String fileName) {
    final base =
        fileName.contains('.') ? fileName.substring(0, fileName.lastIndexOf('.')) : fileName;
    switch (base.toUpperCase()) {
      case 'BLACK':
        return '#000000';
      case 'BLUE':
        return '#0000FF';
      case 'RED':
        return '#FF0000';
      case 'GREEN':
        return '#00FF00';
      default:
        return '#000000';
    }
  }

  Future<void> _loadSignaturesFromDefinitionApi(
    String token,
    IApiService api,
  ) async {
    final result = await api.getDefinition(token);

    await result.when(
      success: (data) async {
        final signaturesJson =
            (data['SIGNATURES'] as List<dynamic>? ?? []);

        if (signaturesJson.isEmpty) {
          await _loadSignaturesFromDb();
          return;
        }

        // تنزيل كل صورة توقيع وحفظها محلياً
        for (final sigJson in signaturesJson) {
          final sigMap = Map<String, dynamic>.from(sigJson);
          final sigName = sigMap['SIGNATURE_NAME']?.toString() ?? '';
          final sigId = sigMap['SIGNATURE_ID'] as int? ?? 0;

          if (sigName.isEmpty) continue;

          final imgResult = await api.getSignatureImage(token, sigId);

          await imgResult.when(
            success: (bytes) async {
              String filePath = '';

              // حفظ الصورة فقط إذا كانت البايتات غير فارغة
              if (bytes.isNotEmpty) {
                final dir = await getApplicationDocumentsDirectory();
                filePath = '${dir.path}/signature_${sigId}_$sigName.png';
                await File(filePath).writeAsBytes(bytes);
              }

              // تحديث أو إدراج في SQLite حتى لو مفيش صورة (mock)
              final safeN = sigName.replaceAll("'", "''");
              final existing = await db.readData(
                  "SELECT * FROM signatures WHERE name = '$safeN'");
              if (existing.isEmpty) {
                await db.insertData(
                  "INSERT INTO signatures (name, signature_path, color, last_used, origin) "
                  "VALUES ('$safeN', '$filePath', '#000000', NULL, '${Signature.originServer}')",
                );
              } else if (filePath.isNotEmpty) {
                await db.updateData(
                  "UPDATE signatures SET signature_path = '$filePath', "
                  "origin = '${Signature.originServer}' "
                  "WHERE name = '$safeN'",
                );
              }
            },
            failure: (_) {},
          );
        }

        // بعد ما حفظنا كل حاجة في SQLite → حمّل منها
        await _loadSignaturesFromDb();
      },
      failure: (_) async {
        await _loadSignaturesFromDb();
      },
    );
  }

  /// ترتيب العرض: توقيعات التابلت (local) أولاً ثم السيرفر، والأحدث أولاً داخل كل مجموعة.
  void _sortSignaturesForDisplay(List<Signature> list) {
    int originRank(Signature s) => s.isLocal ? 0 : 1;
    DateTime sortTime(Signature s) =>
        s.lastUsed ??
        DateTime.fromMillisecondsSinceEpoch(s.id ?? 0, isUtc: true);

    list.sort((a, b) {
      final byOrigin = originRank(a).compareTo(originRank(b));
      if (byOrigin != 0) return byOrigin;
      final byTime = sortTime(b).compareTo(sortTime(a));
      if (byTime != 0) return byTime;
      return (b.id ?? 0).compareTo(a.id ?? 0);
    });
  }

  // ── تحميل التوقيعات من SQLite ─────────────────────────────────
  Future<void> _loadSignaturesFromDb() async {
    final data = await db.readData("SELECT * FROM signatures");
    existingSignatures.clear();
    signatureMap.clear();

    final loaded = <Signature>[];
    for (var item in data) {
      final signature = Signature.fromMap(Map<String, dynamic>.from(item));
      loaded.add(signature);
      if (signature.signaturePath.isNotEmpty) {
        signatureMap[signature.name] = signature;
      }
    }
    _sortSignaturesForDisplay(loaded);
    existingSignatures.assignAll(loaded);
    final withDateCount = loaded.where((s) => s.withDate).length;
    logSignatureDate('_loadSignaturesFromDb', {
      'total': loaded.length,
      'withDateCount': withDateCount,
    });
    hasAnySignature.value = signatureMap.isNotEmpty;
    isGrey.value = signatureMap.isNotEmpty;
    hasChanges.value = false;
  }

  Future<void> pickImages(String name, String color) async {
    final FilePickerResult? image = await FilePicker.platform.pickFiles(
      initialDirectory: '/storage/emulated/0/Download',
    );
    if (image != null && image.paths.single != null) {
      final signature = Signature(
        name: name,
        signaturePath: image.paths.single!,
        color: color,
      );
      signatureMap[name] = signature;
      hasAnySignature.value = true;
      isGrey.value = false; // Reset grey state when new image is picked
      hasChanges.value = true; // Set changes when new image is picked
    }
  }

  Future<void> saveSignatures() async {
    isSaving.value = true;
    try {
      // First, clear all existing signatures
      await db.deleteData("DELETE FROM signatures");

      // Then save any new signatures and capture their IDs
      for (var signature in signatureMap.values) {
        if (signature.signaturePath.trim().isEmpty) continue;

        final lastUsed = signature.lastUsed?.toIso8601String() ?? '';
        final origin = signature.origin == Signature.originServer
            ? Signature.originServer
            : Signature.originLocal;
        final result = await db.insertData(
          "INSERT INTO signatures (name, signature_path, color, last_used, origin, with_date, date_stroke_width) "
          "VALUES ('${signature.name}', '${signature.signaturePath}', '${signature.color}', '$lastUsed', '$origin', "
          "${signature.withDate ? 1 : 0}, "
          "${signature.withDate && signature.dateStrokeWidth != null ? signature.dateStrokeWidth : 'NULL'})",
        );

        // Update the signature with the generated ID
        signatureMap[signature.name] = signature.copyWith(id: result as int?);
      }

      await loadExistingSignatures();
      showStatusSnackbar('نجاح', 'تم حفظ التوقيعات بنجاح', isSuccess: true);
      hasChanges.value = false; // Reset changes after saving
    } catch (e) {
      showStatusSnackbar('خطأ', '$e', isSuccess: false);
    } finally {
      isSaving.value = false;
    }
  }

  Future<void> addSignature({
    required String name,
    required String color,
    required String signaturePath,
    bool withDate = false,
    double? dateStrokeWidth,
  }) async {
    final now = DateTime.now().toIso8601String();
    final safeName = name.replaceAll("'", "''");
    final safePath = signaturePath.replaceAll("'", "''");
    final safeColor = color.replaceAll("'", "''");
    final strokeSql = withDate && dateStrokeWidth != null
        ? dateStrokeWidth.toString()
        : 'NULL';
    final result = await db.insertData(
      "INSERT INTO signatures (name, signature_path, color, last_used, origin, with_date, date_stroke_width) "
      "VALUES ('$safeName', '$safePath', '$safeColor', '$now', '${Signature.originLocal}', "
      "${withDate ? 1 : 0}, $strokeSql)",
    );

    // Create signature with the generated ID
    final signature = Signature(
      id: result as int?,
      name: name,
      color: color,
      signaturePath: signaturePath,
      lastUsed: DateTime.now(),
      origin: Signature.originLocal,
      withDate: withDate,
      dateStrokeWidth: withDate ? dateStrokeWidth : null,
    );

    existingSignatures.insert(0, signature);
    _sortSignaturesForDisplay(existingSignatures);
    existingSignatures.refresh();
    logSignatureDate('addSignature saved', {
      'name': name,
      'withDate': withDate,
      'dateStrokeWidth': dateStrokeWidth,
      'id': signature.id,
    });
    update();
  }

  /// تعديل اسم توقيع محفوظ.
  Future<bool> renameSignature({
    required int signatureId,
    required String oldName,
    required String newName,
  }) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) {
      showStatusSnackbar(
        'تنبيه',
        'اسم التوقيع لا يمكن أن يكون فارغاً',
        isSuccess: false,
      );
      return false;
    }
    if (trimmed == oldName) {
      return true;
    }

    try {
      final safeNew = trimmed.replaceAll("'", "''");
      final duplicates = await db.readData(
        "SELECT id FROM signatures WHERE name = '$safeNew' AND id != $signatureId",
      );
      if (duplicates.isNotEmpty) {
        showStatusSnackbar(
          'تنبيه',
          'يوجد توقيع آخر بنفس الاسم',
          isSuccess: false,
        );
        return false;
      }

      await db.updateData(
        "UPDATE signatures SET name = '$safeNew' WHERE id = $signatureId",
      );

      if (signatureMap.containsKey(oldName)) {
        final updated = signatureMap[oldName]!.copyWith(
          id: signatureId,
          name: trimmed,
        );
        signatureMap.remove(oldName);
        signatureMap[trimmed] = updated;
      }

      void syncLastChosen(Rx<Signature?> holder) {
        final current = holder.value;
        if (current == null) return;
        if (current.id == signatureId || current.name == oldName) {
          holder.value = current.copyWith(id: signatureId, name: trimmed);
        }
      }

      syncLastChosen(lastChosenSignatureWared);
      syncLastChosen(lastChosenSignatureSader);

      await loadExistingSignatures();
      showStatusSnackbar(
        'نجاح',
        'تم تعديل اسم التوقيع',
        isSuccess: true,
      );
      return true;
    } catch (e) {
      showStatusSnackbar(
        'خطأ',
        'حدث خطأ أثناء تعديل اسم التوقيع',
        isSuccess: false,
      );
      return false;
    }
  }

  // حذف توقيع محلي فقط — توقيعات السيرفر لا تُحذف من التطبيق
  Future<void> deleteSignature(String label) async {
    try {
      final safePath = label.replaceAll("'", "''");
      final rows = await db.readData(
        "SELECT * FROM signatures WHERE signature_path = '$safePath' LIMIT 1",
      );
      if (rows.isEmpty) {
        showStatusSnackbar('تنبيه', 'التوقيع غير موجود', isSuccess: false);
        return;
      }

      final signature = Signature.fromMap(Map<String, dynamic>.from(rows.first));
      if (!signature.canDelete) {
        showStatusSnackbar(
          'تنبيه',
          'لا يمكن حذف توقيع قادم من السيرفر',
          isSuccess: false,
        );
        return;
      }

      await db.deleteData(
        "DELETE FROM signatures WHERE signature_path = '$safePath' "
        "AND origin = '${Signature.originLocal}'",
      );

      if (signatureMap.containsKey(label)) {
        signatureMap.remove(label);
      }

      await _loadSignaturesFromDb();
      hasAnySignature.value = signatureMap.isNotEmpty;
      hasChanges.value = true;

      showStatusSnackbar(
        'نجاح',
        'تم حذف التوقيع بنجاح',
        isSuccess: true,
      );
    } catch (e) {
      showStatusSnackbar('خطأ', 'حدث خطأ أثناء حذف التوقيع', isSuccess: false);
    }
  }

  /// Remove the signature from local map (not database)
  void removeSelectedSignature(String label) {
    signatureMap.remove(label);
    hasAnySignature.value = signatureMap.isNotEmpty; // Update button state
    hasChanges.value = true; // Set changes when signature is removed
  }

  /// Update the last_used timestamp when a signature is used
  Future<void> updateSignatureLastUsed(int signatureId) async {
    try {
      final now = DateTime.now().toIso8601String();
      await db.updateData(
          "UPDATE signatures SET last_used = '$now' WHERE id = $signatureId");
      // Refresh the signatures list
      await loadExistingSignatures();
    } catch (e) {
      }
  }

  /// Get the last used signature for wared documents
  Signature? getLastUsedSignatureWared() {
    try {
      if (existingSignatures.isEmpty) return null;

      // First try to find a green signature with the most recent last_used timestamp
      final greenSignatures = existingSignatures
          .where((sig) => sig.lastUsed != null && _isGreenSignature(sig.color))
          .toList();

      if (greenSignatures.isNotEmpty) {
        // Return the most recently used green signature
        return greenSignatures
            .reduce((a, b) => a.lastUsed!.isAfter(b.lastUsed!) ? a : b);
      }

      // If no green signatures with last_used, fall back to default green signature
      final defaultGreenSignature = getDefaultWaredSignature();
      return defaultGreenSignature;
    } catch (e) {
      return null;
    }
  }

    /// Get the last used signature for sader documents
  Signature? getLastUsedSignatureSader() {
    try {
      if (existingSignatures.isEmpty) return null;

      // First try to find a black signature with the most recent last_used timestamp
      final blackSignatures = existingSignatures
          .where((sig) {
            final isBlack = _isBlackSignature(sig.color);
            final hasLastUsed = sig.lastUsed != null;
            return hasLastUsed && isBlack;
          })
          .toList();
      
      if (blackSignatures.isNotEmpty) {
        // Return the most recently used black signature
        final result = blackSignatures
            .reduce((a, b) => a.lastUsed!.isAfter(b.lastUsed!) ? a : b);
        return result;
      }

      // If no black signatures with last_used, fall back to default black signature
      final defaultBlackSignature = getDefaultSaderSignature();
      return defaultBlackSignature;
    } catch (e) {
      return null;
    }
  }

  /// Get the last used signature (general method - kept for backward compatibility)
  Signature? getLastUsedSignature() {
    try {
      if (existingSignatures.isEmpty) return null;

      // Find the signature with the most recent last_used timestamp
      Signature? lastUsed = existingSignatures
          .where((sig) => sig.lastUsed != null)
          .reduce((a, b) => a.lastUsed!.isAfter(b.lastUsed!) ? a : b);

      return lastUsed;
    } catch (e) {
      return null;
    }
  }

  /// Get default signature for wared documents (green signature)
  Signature? getDefaultWaredSignature() {
    try {
      // First try to find a green signature
      final greenSignature = existingSignatures.where((sig) {
        final color = sig.color.toLowerCase();

        // Check for various green color formats
        final isGreen = color.contains('#00ff00') ||
            color.contains('#00ff') ||
            color.contains('green') ||
            color.contains('00ff00') ||
            color.contains('00ff') ||
            // Check for ARGB format green colors
            color.contains('ff4caf50') || // Material Design Green
            color.contains('4caf50') || // Material Design Green (no alpha)
            color.contains('ff00ff00') || // Pure green
            color.contains('00ff00') || // Pure green (no alpha)
            color.contains('ff00ff') || // Pure green (no alpha, shorter)
            color.contains('00ff') || // Pure green (no alpha, shorter)
            // Check if the color has high green component (G > R and G > B)
            _isGreenByComponents(color);

        return isGreen;
      }).firstOrNull;

      if (greenSignature != null) {
        return greenSignature;
      }

      // If no green signature, return the first available signature
      if (existingSignatures.isNotEmpty) {
        return existingSignatures.first;
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  /// Get default signature for sader documents (black signature)
  Signature? getDefaultSaderSignature() {
    try {
      // First try to find a black signature
      final blackSignature = existingSignatures.where((sig) {
        final color = sig.color.toLowerCase();

        // Check for various black color formats
        final isBlack = color.contains('black') ||
            color.contains('#000000') ||
            color.contains('#000') ||
            // Check for ARGB format black colors
            color.contains('ff000000') || // ARGB black
            color.contains('000000') || // RGB black (no alpha)
            color.contains('ff000') || // ARGB black (shorter)
            color.contains('000') || // RGB black (shorter)
            // Check if the color has very low RGB values (near black)
            _isBlackByComponents(color);

        return isBlack;
      }).firstOrNull;

      if (blackSignature != null) {
        return blackSignature;
      }

      // If no black signature, return the first available signature
      if (existingSignatures.isNotEmpty) {
        return existingSignatures.first;
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  /// Helper method to check if a color is green
  bool _isGreenSignature(String colorHex) {
    final color = colorHex.toLowerCase();

    // Check for various green color formats
    return color.contains('#00ff00') ||
        color.contains('#00ff') ||
        color.contains('green') ||
        color.contains('00ff00') ||
        color.contains('00ff') ||
        // Check for ARGB format green colors
        color.contains('ff4caf50') || // Material Design Green
        color.contains('4caf50') || // Material Design Green (no alpha)
        color.contains('ff00ff00') || // Pure green
        color.contains('00ff00') || // Pure green (no alpha)
        color.contains('ff00ff') || // Pure green (no alpha, shorter)
        color.contains('00ff') || // Pure green (no alpha, shorter)
        // Check if the color has high green component (G > R and G > B)
        _isGreenByComponents(color);
  }

  /// Helper method to check if a color is black
  bool _isBlackSignature(String colorHex) {
    final color = colorHex.toLowerCase();

    // Check for various black color formats
    return color.contains('black') ||
        color.contains('#000000') ||
        color.contains('#000') ||
        // Check for ARGB format black colors
        color.contains('ff000000') || // ARGB black
        color.contains('000000') || // RGB black (no alpha)
        color.contains('ff000') || // ARGB black (shorter)
        color.contains('000') || // RGB black (shorter)
        // Check if the color has very low RGB values (near black)
        _isBlackByComponents(color);
  }

  /// Helper method to check if a color is black by analyzing its RGB components
  bool _isBlackByComponents(String colorHex) {
    try {
      // Remove any prefix and ensure we have a valid hex color
      String cleanColor = colorHex.replaceAll('#', '').replaceAll('0x', '');

      // Handle different color formats
      if (cleanColor.length == 6) {
        // RGB format: RRGGBB
        final r = int.parse(cleanColor.substring(0, 2), radix: 16);
        final g = int.parse(cleanColor.substring(2, 4), radix: 16);
        final b = int.parse(cleanColor.substring(4, 6), radix: 16);

        // Check if all RGB components are very low (near black)
        return r < 50 && g < 50 && b < 50;
      } else if (cleanColor.length == 8) {
        // ARGB format: AARRGGBB
        final r = int.parse(cleanColor.substring(2, 4), radix: 16);
        final g = int.parse(cleanColor.substring(4, 6), radix: 16);
        final b = int.parse(cleanColor.substring(6, 8), radix: 16);

        // Check if all RGB components are very low (near black)
        return r < 50 && g < 50 && b < 50;
      }

      return false;
    } catch (e) {
      return false;
    }
  }

  /// Helper method to check if a color is green by analyzing its RGB components
  bool _isGreenByComponents(String colorHex) {
    try {
      // Remove any prefix and ensure we have a valid hex color
      String cleanColor = colorHex.replaceAll('#', '').replaceAll('0x', '');

      // Handle different color formats
      if (cleanColor.length == 6) {
        // RGB format: RRGGBB
        final r = int.parse(cleanColor.substring(0, 2), radix: 16);
        final g = int.parse(cleanColor.substring(2, 4), radix: 16);
        final b = int.parse(cleanColor.substring(4, 6), radix: 16);

        // Check if green is the dominant component
        return g > r &&
            g > b &&
            g > 100; // Green should be > 100 to be considered green
      } else if (cleanColor.length == 8) {
        // ARGB format: AARRGGBB
        final r = int.parse(cleanColor.substring(2, 4), radix: 16);
        final b = int.parse(cleanColor.substring(6, 8), radix: 16);
        final g = int.parse(cleanColor.substring(4, 6), radix: 16);

        // Check if green is the dominant component
        return g > r &&
            g > b &&
            g > 100; // Green should be > 100 to be considered green
      }

      return false;
    } catch (e) {
      return false;
    }
  }
}
