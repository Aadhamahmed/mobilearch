import 'dart:convert';
import 'dart:io';
import 'package:awesome_dialog/awesome_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/core/services/tabadol_bridge.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// مساعِد مشاركة المستندات عبر تطبيق «تبادل».
class TabadolShareHelper {
  static const Set<String> _allowedShareUsernames = {'MSM'};

  /// يحدد ما إذا كان اسم المستخدم مسموحاً له بعرض أزرار المشاركة لتبادل
  /// (مطابقة حرفية بحروف كبيرة — uppercase exact match).
  static bool isAllowedUsername(String? username) {
    final normalized = username?.trim() ?? '';
    if (normalized.isEmpty) return false;
    return _allowedShareUsernames.contains(normalized);
  }

  /// يتحقق مما إذا كان المستخدم المسجّل دخوله حالياً مسموحاً له بالمشاركة لتبادل.
  /// يقرأ أولاً من `user_data` (المحدّثة في الدخول الأونلاين والأوفلاين)،
  /// ثم يرجع إلى `login_user` كبديل فقط إن لم يوجد اسم مستخدم في `user_data`.
  static bool isAllowedForCurrentUser({SharedPreferences? prefs}) {
    final resolvedPrefs = prefs ??
        (Get.isRegistered<MyServices>()
            ? Get.find<MyServices>().sharedPreferences
            : null);
    if (resolvedPrefs == null) return false;

    final username = _readActiveSessionUsername(resolvedPrefs);
    return isAllowedUsername(username);
  }

  static String? _readActiveSessionUsername(SharedPreferences prefs) {
    for (final key in const ['user_data', 'login_user']) {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final value = (decoded['username'] ??
                  decoded['USERNAME'] ??
                  decoded['USER_NAME'])
              ?.toString()
              .trim();
          if (value != null && value.isNotEmpty) {
            return value;
          }
        }
      } catch (_) {}
    }
    return null;
  }
  /// بدء تدفق المشاركة الكامل:
  /// 1. التحقق من وجود الملف
  /// 2. استعلام جهات الاتصال من تطبيق تبادل
  /// 3. إظهار نافذة اختيار المستلمين
  /// 4. تحويل المسار إلى Content URI
  /// 5. إرسال المستند عبر الـ Platform Channel
  /// 6. إظهار رسالة النجاح أو الخطأ
  static Future<void> shareDocument({
    required BuildContext context,
    required String filePath,
    String? docId,
    String? title,
  }) async {
    final overallSw = Stopwatch()..start();
    debugPrint('\n============================================================');
    debugPrint('🚀 [TABADOL DEBUG] بدء عملية المشاركة إلى تطبيق تبادل');
    debugPrint('============================================================');
    debugPrint('[TABADOL DEBUG] بيانات المستند:');
    if (docId != null) debugPrint('   - ID: $docId');
    if (title != null) debugPrint('   - Title / Subject: $title');
    debugPrint('   - File Path: $filePath');

    final file = File(filePath);
    final exists = filePath.isNotEmpty && file.existsSync();
    debugPrint('   - File Exists: $exists');
    if (exists) {
      final sizeBytes = file.lengthSync();
      debugPrint(
          '   - File Size: ${(sizeBytes / 1024).toStringAsFixed(1)} KB ($sizeBytes bytes)');
    }

    if (!exists) {
      debugPrint('❌ [TABADOL DEBUG] ملف المكاتبة غير موجود في المسار: $filePath');
      if (context.mounted) {
        showResultDialog(
          context: context,
          title: 'تنبيه',
          message: 'ملف المكاتبة غير موجود على الجهاز',
          success: false,
        );
      }
      return;
    }

    try {
      debugPrint(
          '\n[TABADOL DEBUG] الخطوة (1/3): استعلام جهات الاتصال من تبادل...');
      final contacts = await TabadolBridge.pickContacts();
      if (!context.mounted) {
        debugPrint(
            '⚠️ [TABADOL DEBUG] الصفحة لم تعد معروضة (not mounted) بعد pickContacts');
        return;
      }
      if (contacts.isEmpty) {
        debugPrint(
            '⚠️ [TABADOL DEBUG] لم يتم اختيار أو استرجاع أي جهة اتصال من تبادل');
        showResultDialog(
          context: context,
          title: 'تنبيه',
          message: 'لم يتم اختيار أي جهة اتصال من تطبيق تبادل',
          success: false,
        );
        return;
      }

      debugPrint(
          '\n[TABADOL DEBUG] الخطوة (2/3): عرض نافذة اختيار المستلمين للمستخدم...');
      final unitName = await _ownBranchName();
      debugPrint('[TABADOL DEBUG] فرع المستخدم: "$unitName"');
      if (!context.mounted) return;
      final chosen = await showRecipientsDialog(
        context: context,
        contacts: contacts,
        unitName: unitName,
      );
      if (!context.mounted) return;
      if (chosen == null || chosen.isEmpty) {
        debugPrint(
            'ℹ️ [TABADOL DEBUG] تم إلغاء اختيار المستلمين أو إغلاق النافذة');
        return;
      }
      debugPrint('[TABADOL DEBUG] تم اعتماد المستلمين (${chosen.length}):');
      for (final c in chosen) {
        debugPrint('   - @${c.username} (${c.displayName}) - ${c.organization}');
      }

      debugPrint(
          '\n[TABADOL DEBUG] الخطوة (3/3): تجهيز الرابط والإرسال الفعلي...');
      final uri = await TabadolBridge.contentUriForFile(filePath);
      debugPrint('[TABADOL DEBUG] رابط الملف الجاهز: $uri');

      final reqId = TabadolBridge.newRequestId();
      debugPrint(
          '[TABADOL DEBUG] بدء استدعاء sendContent مع requestId: $reqId');

      final count = await TabadolBridge.sendContent(
        usernames: chosen.map((contact) => contact.username).toList(),
        uris: [uri],
        requestId: reqId,
      );
      if (!context.mounted) return;
      overallSw.stop();
      debugPrint(
          '\n============================================================');
      debugPrint('✅ [TABADOL DEBUG] نجح الإرسال بنجاح!');
      debugPrint('   - عدد المستلمين المؤكدين: $count');
      debugPrint(
          '   - إجمالي الوقت المستغرق: ${overallSw.elapsedMilliseconds} ms (${(overallSw.elapsedMilliseconds / 1000).toStringAsFixed(1)} ثانية)');
      debugPrint(
          '============================================================\n');

      showResultDialog(
        context: context,
        title: 'تم الإرسال بنجاح',
        message:
            'تمت مشاركة المكاتبة بنجاح مع عدد $count جهة اتصال عبر تطبيق تبادل.',
        success: true,
      );
    } on PlatformException catch (error) {
      if (!context.mounted) return;
      overallSw.stop();
      debugPrint(
          '\n============================================================');
      debugPrint('❌ [TABADOL DEBUG] فشل الإرسال (PlatformException)!');
      debugPrint('   - Code: ${error.code}');
      debugPrint('   - Message: ${error.message}');
      debugPrint('   - Details: ${error.details}');
      debugPrint(
          '   - إجمالي الوقت المستغرق قبل الفشل: ${overallSw.elapsedMilliseconds} ms (${(overallSw.elapsedMilliseconds / 1000).toStringAsFixed(1)} ثانية)');
      debugPrint(
          '============================================================\n');

      final userMessage = (error.message != null && error.message!.isNotEmpty)
          ? error.message!
          : 'تعذر فتح أو إرسال المكاتبة عبر تطبيق تبادل';

      showResultDialog(
        context: context,
        title: 'تعذر الإرسال',
        message: userMessage,
        success: false,
      );
    } catch (error, stack) {
      if (!context.mounted) return;
      overallSw.stop();
      debugPrint(
          '\n============================================================');
      debugPrint('❌ [TABADOL DEBUG] استثناء غير متوقع (Exception): $error');
      debugPrint('   - StackTrace:\n$stack');
      debugPrint(
          '============================================================\n');

      showResultDialog(
        context: context,
        title: 'خطأ',
        message: error.toString(),
        success: false,
      );
    }
  }

  /// نافذة حوار عرض نتيجة المشاركة (نجاح أو فشل/تحذير)
  static void showResultDialog({
    required BuildContext context,
    required String title,
    required String message,
    bool success = true,
  }) {
    if (!context.mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final width = MediaQuery.of(context).size.width;
    final dialogWidth = width > 600 ? 460.0 : width * 0.90;

    AwesomeDialog(
      context: context,
      dialogType: success ? DialogType.success : DialogType.warning,
      animType: AnimType.bottomSlide,
      width: dialogWidth,
      dialogBorderRadius: BorderRadius.circular(20),
      dialogBackgroundColor:
          isDark ? const Color(0xFF1E293B) : Colors.white,
      title: title,
      titleTextStyle: TextStyle(
        fontFamily: 'Cairo',
        fontSize: 19,
        fontWeight: FontWeight.bold,
        color: isDark
            ? Colors.white
            : (success ? AppColor.successColor : AppColor.warningColor),
      ),
      desc: message,
      descTextStyle: TextStyle(
        fontFamily: 'Cairo',
        fontSize: 14,
        color: isDark ? Colors.white70 : Colors.black87,
        height: 1.5,
      ),
      btnOk: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor:
              success ? AppColor.successColor : AppColor.primaryColor,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(
          'حسناً',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.bold,
            color: Colors.white,
            fontSize: 14,
          ),
        ),
      ),
    ).show();
  }

  /// نافذة اختيار المستلمين من قائمة جهات اتصال تطبيق تبادل
  static Future<List<TabadolContact>?> showRecipientsDialog({
    required BuildContext context,
    required List<TabadolContact> contacts,
    String unitName = '',
  }) async {
    List<TabadolContact>? selected;

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      useSafeArea: false,
      builder: (ctx) {
        final mq = MediaQuery.of(ctx);
        final size = mq.size;
        final safe = mq.padding;
        final keyboard = mq.viewInsets.bottom;
        final isDark = Theme.of(ctx).brightness == Brightness.dark;

        final insetH = size.width < 520 ? 12.0 : 20.0;
        final insetTop = (safe.top > 0 ? safe.top : 8.0) + 8.0;
        final insetBottom = (safe.bottom > 0 ? safe.bottom : 8.0) + 8.0;
        final availableW = (size.width - insetH * 2).clamp(0.0, size.width);
        final availableH =
            (size.height - insetTop - insetBottom).clamp(0.0, size.height);
        final dialogHeight = (availableH - keyboard).clamp(0.0, availableH);
        final dialogWidth = _tabadolDialogWidth(size.width, availableW);
        final scaler = mq.textScaler.clamp(
          minScaleFactor: 1.0,
          maxScaleFactor: 1.2,
        );

        return Dialog(
          alignment: Alignment.topCenter,
          insetPadding:
              EdgeInsets.fromLTRB(insetH, insetTop, insetH, insetBottom),
          insetAnimationDuration: Duration.zero,
          backgroundColor:
              isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: MediaQuery(
            data: mq.copyWith(textScaler: scaler),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = dialogWidth.clamp(0.0, constraints.maxWidth);
                final height = dialogHeight.clamp(0.0, constraints.maxHeight);
                final narrow = width < 520;
                return SizedBox(
                  width: width,
                  height: height,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      narrow ? 12 : 16,
                      12,
                      narrow ? 12 : 16,
                      12,
                    ),
                    child: TabadolRecipientsDialog(
                      contacts: contacts,
                      unitName: unitName,
                      onSend: (chosen) {
                        selected = chosen;
                        Navigator.of(ctx).pop();
                      },
                      onCancel: () {
                        selected = null;
                        Navigator.of(ctx).pop();
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );

    return selected;
  }

  static double _tabadolDialogWidth(double screenW, double availableW) {
    if (availableW <= 0) return 0;
    final double target;
    if (screenW >= 1200) {
      target = screenW * 0.55;
    } else if (screenW >= 900) {
      target = screenW * 0.68;
    } else if (screenW >= 700) {
      target = screenW * 0.82;
    } else {
      target = availableW;
    }
    return target.clamp(0.0, availableW);
  }

  static Future<String> _ownBranchName() async {
    try {
      if (!Get.isRegistered<MyServices>()) return '';
      final prefs = Get.find<MyServices>().sharedPreferences;
      final username = prefs.getString('username')?.trim() ?? '';
      final db = SqlDb();
      final codes = <String>[];
      void takeCode(String? raw) {
        final code = raw?.trim() ?? '';
        if (code.isEmpty || codes.contains(code)) return;
        codes.add(code);
      }

      if (username.isNotEmpty) {
        final esc = username.replaceAll("'", "''");
        final rows = await db.readData(
          "SELECT branch_code FROM users WHERE username = '$esc' LIMIT 1",
        );
        if (rows.isNotEmpty) {
          takeCode(rows.first['branch_code']?.toString());
        }
      }
      for (final key in ['login_user', 'user_data']) {
        try {
          final raw = prefs.getString(key);
          if (raw == null || raw.isEmpty) continue;
          final decoded = jsonDecode(raw);
          if (decoded is Map) takeCode(decoded['branch_code']?.toString());
        } catch (_) {}
      }

      final names = <String>[];
      for (final code in codes) {
        final codeEsc = code.replaceAll("'", "''");
        final branches = await db.readData(
          "SELECT branch_name FROM branches WHERE branch_code = '$codeEsc' LIMIT 1",
        );
        if (branches.isEmpty) continue;
        final name = branches.first['branch_name']?.toString().trim() ?? '';
        if (name.isEmpty || names.contains(name)) continue;
        names.add(name);
      }
      return names.join(' | ');
    } catch (e) {
      debugPrint('[TABADOL] تعذر قراءة اسم الفرع: $e');
      return '';
    }
  }
}

class TabadolRecipientsDialog extends StatefulWidget {
  const TabadolRecipientsDialog({
    super.key,
    required this.contacts,
    this.unitName = '',
    this.onSend,
    this.onCancel,
  });

  final List<TabadolContact> contacts;
  final String unitName;
  final ValueChanged<List<TabadolContact>>? onSend;
  final VoidCallback? onCancel;

  @override
  State<TabadolRecipientsDialog> createState() =>
      _TabadolRecipientsDialogState();
}

class _TabadolRecipientsDialogState extends State<TabadolRecipientsDialog> {
  final Set<TabadolContact> _selected = {};
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _searchQuery = '';
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    final valid = widget.contacts.where((c) => c.hasValidUsername).toList();
    if (valid.length == 1) {
      _selected.add(valid.first);
    }
  }

  @override
  void dispose() {
    _searchFocus.dispose();
    _searchController.dispose();
    super.dispose();
  }

  List<TabadolContact> get _filteredContacts {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return widget.contacts;
    return widget.contacts.where((contact) {
      final name = contact.displayName.toLowerCase();
      final username = contact.username.toLowerCase();
      final job = contact.jobTitle.toLowerCase();
      final section = contact.section.toLowerCase();
      final org = contact.organization.toLowerCase();
      final description = contact.description.toLowerCase();
      return name.contains(query) ||
          username.contains(query) ||
          job.contains(query) ||
          section.contains(query) ||
          org.contains(query) ||
          description.contains(query);
    }).toList();
  }

  static const _orgFillers = {
    'مركز',
    'المركز',
    'اداره',
    'اعمال',
    'فرع',
    'هيئه',
    'وحده',
    'قسم',
    'اركان',
  };

  static String _normOrg(String value) {
    return value
        .trim()
        .replaceAll('\u0640', '')
        .replaceAll(RegExp(r'[\u064B-\u0652\u0670]'), '')
        .replaceAll(RegExp('[أإآ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('\u06CC', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll(RegExp(r'\s+'), ' ')
        .toLowerCase();
  }

  /// يشيل كلمات التنظيم العامة عشان «مركز التحول الرقمي»
  /// يطابق «مركز ادارة اعمال التحول الرقمي».
  static String _coreOrg(String normalized) {
    return normalized
        .split(' ')
        .where((token) => token.length >= 2 && !_orgFillers.contains(token))
        .join(' ');
  }

  static bool _coresMatch(String a, String b) {
    if (a.isEmpty || b.isEmpty) return false;
    if (a == b) return true;
    final aCount = a.split(' ').where((token) => token.isNotEmpty).length;
    final bCount = b.split(' ').where((token) => token.isNotEmpty).length;
    if (aCount < 2 || bCount < 2) return false;
    final shorter = a.length <= b.length ? a : b;
    final longer = a.length <= b.length ? b : a;
    return longer.contains(shorter);
  }

  bool _isMyNotes(TabadolContact contact) {
    final blob = _normOrg(
      '${contact.displayName} ${contact.username} ${contact.section} ${contact.organization} ${contact.description}',
    );
    return blob.contains('ملاحظاتي') || blob.contains('ملاحظاتى');
  }

  bool _sameUnit(String value) {
    final field = _normOrg(value);
    if (field.isEmpty) return false;
    final units = widget.unitName
        .split('|')
        .map(_normOrg)
        .where((unit) => unit.isNotEmpty);
    final fieldCore = _coreOrg(field);
    for (final unit in units) {
      if (field == unit) return true;
      final shorter = field.length < unit.length ? field : unit;
      if (shorter.length >= 4 &&
          (field.contains(unit) || unit.contains(field))) {
        return true;
      }
      if (_coresMatch(fieldCore, _coreOrg(unit))) return true;
    }
    return false;
  }

  bool _isInternal(TabadolContact contact) {
    if (_isMyNotes(contact)) return true;
    if (_sameUnit(contact.jobTitle) ||
        _sameUnit(contact.organization) ||
        _sameUnit(contact.section) ||
        _sameUnit(contact.description)) {
      return true;
    }
    return false;
  }

  String? _cleanOrg(String value) {
    var text = value.trim();
    if (text.isEmpty) return null;
    text = text
        .replaceAll('رؤساء أركان الجهات الأخرى', '')
        .replaceAll('رؤساء اركان الجهات الاخرى', '')
        .replaceAll('الجهات الأخرى', '')
        .replaceAll('الجهات الاخرى', '')
        .replaceAll('•', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (text.isEmpty) return null;
    final n = _normOrg(text);
    if (n == 'رؤساء اركان' || n == 'خارجي' || n == 'داخلي') return null;
    return text;
  }

  String _orgGroupLabel(TabadolContact contact) {
    for (final value in [
      contact.organization,
      contact.section,
      contact.description,
    ]) {
      final cleaned = _cleanOrg(value);
      if (cleaned != null) return cleaned;
    }
    return 'بدون جهة';
  }

  List<MapEntry<String, List<TabadolContact>>> _groupByOrg(
    List<TabadolContact> contacts,
  ) {
    final order = <String>[];
    final grouped = <String, List<TabadolContact>>{};
    final labels = <String, String>{};
    for (final contact in contacts) {
      final label = _orgGroupLabel(contact);
      final key = _normOrg(label);
      final members = grouped.putIfAbsent(key, () {
        order.add(key);
        labels[key] = label;
        return <TabadolContact>[];
      });
      members.add(contact);
    }
    return [for (final key in order) MapEntry(labels[key]!, grouped[key]!)];
  }

  void _toggleSection(List<TabadolContact> contacts) {
    final valid = contacts.where((c) => c.hasValidUsername).toList();
    final allSelected =
        valid.isNotEmpty && valid.every((c) => _selected.contains(c));
    setState(() {
      if (allSelected) {
        for (final contact in valid) {
          _selected.remove(contact);
        }
      } else {
        _selected.addAll(valid);
      }
    });
  }

  static const _avatarPalette = <Color>[
    Color(0xFF03416A),
    Color(0xFF0F766E),
    Color(0xFFB45309),
    Color(0xFF7C3AED),
    Color(0xFFBE185D),
    Color(0xFF0369A1),
    Color(0xFF15803D),
    Color(0xFFC2410C),
    Color(0xFF4338CA),
    Color(0xFF0E7490),
    Color(0xFFA16207),
    Color(0xFF9333EA),
  ];

  Color _avatarColor(String initial) {
    final letter = _normOrg(initial);
    if (letter.isEmpty) return const Color(0xFF64748B);
    return _avatarPalette[letter.codeUnitAt(0) % _avatarPalette.length];
  }

  Widget _buildTabs(
    bool isDark,
    int othersCount,
    int internalCount, {
    bool compact = false,
  }) {
    Widget tab(String label, int count, int index) {
      final selected = _tabIndex == index;
      return Expanded(
        child: InkWell(
          onTap: () => setState(() => _tabIndex = index),
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: EdgeInsets.symmetric(vertical: compact ? 6 : 8),
            decoration: BoxDecoration(
              color: selected ? AppColor.primaryColor : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: AppColor.primaryColor.withValues(alpha: 0.22),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$label  $count',
                textAlign: TextAlign.center,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: compact ? 14 : 16,
                  fontWeight: FontWeight.w800,
                  color: selected
                      ? Colors.white
                      : (isDark ? Colors.white70 : const Color(0xFF475569)),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          tab('داخلي', internalCount, 0),
          tab('خارجي', othersCount, 1),
        ],
      ),
    );
  }

  Widget _buildCheck({
    required bool value,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: 22,
      height: 22,
      child: Checkbox(
        value: value,
        onChanged: enabled ? (_) => onTap() : null,
        activeColor: AppColor.primaryColor,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        side: BorderSide(
          color: enabled ? const Color(0xFF94A3B8) : const Color(0xFFCBD5E1),
          width: 1.4,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
    );
  }

  Widget _buildSelectAllRow(List<TabadolContact> shown, bool isDark) {
    final valid = shown.where((c) => c.hasValidUsername).toList();
    final sectionSelected =
        valid.isNotEmpty && valid.every((c) => _selected.contains(c));
    return Align(
      alignment: Alignment.centerLeft,
      child: InkWell(
        onTap: valid.isEmpty ? null : () => _toggleSection(shown),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'تحديد الكل',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : AppColor.primaryColor,
                ),
              ),
              IgnorePointer(
                child: _buildCheck(
                  value: sectionSelected,
                  enabled: valid.isNotEmpty,
                  onTap: () {},
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGroupCard(
    String title,
    List<TabadolContact> members,
    bool isDark,
  ) {
    final valid = members.where((c) => c.hasValidUsername).toList();
    final allSelected =
        valid.isNotEmpty && valid.every((c) => _selected.contains(c));
    final headerColor = isDark
        ? const Color(0xFF0F3A54)
        : const Color(0xFFE4EEF4);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: allSelected
              ? AppColor.primaryColor.withValues(alpha: 0.45)
              : (isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
        ),
      ),
      child: Column(
        children: [
          Material(
            color: headerColor,
            child: InkWell(
              onTap: valid.isEmpty ? null : () => _toggleSection(members),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.corporate_fare_rounded,
                      size: 18,
                      color: isDark
                          ? AppColor.secondaryColor
                          : AppColor.primaryColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$title  (${members.length})',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : AppColor.primaryColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IgnorePointer(
                      child: _buildCheck(
                        value: allSelected,
                        enabled: valid.isNotEmpty,
                        onTap: () {},
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Divider(
            height: 1,
            color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
          ),
          ...members.asMap().entries.map((entry) {
            return _buildContactTile(
              entry.value,
              isDark,
              groupLabel: title,
              nested: true,
              showDivider: entry.key < members.length - 1,
            );
          }),
        ],
      ),
    );
  }

  List<Widget> _buildExternalGroups(
    List<TabadolContact> contacts,
    bool isDark,
  ) {
    return [
      for (final group in _groupByOrg(contacts))
        _buildGroupCard(group.key, group.value, isDark),
    ];
  }

  Widget _buildContactsList(List<TabadolContact> shown, bool isDark) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        if (_tabIndex == 1)
          ..._buildExternalGroups(shown, isDark)
        else
          ...shown.map(
            (contact) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _buildContactTile(contact, isDark),
            ),
          ),
      ],
    );
  }

  Widget _buildContactTile(
    TabadolContact contact,
    bool isDark, {
    String? groupLabel,
    bool nested = false,
    bool showDivider = false,
  }) {
    final isSelected = _selected.contains(contact);
    final isValid = contact.hasValidUsername;
    final subtitleParts = [
      contact.jobTitle,
      contact.section,
      if (!nested) contact.organization,
      if (!nested) contact.description,
    ].where((p) => p.trim().isNotEmpty).toList();
    if (groupLabel != null) {
      final g = _normOrg(groupLabel);
      subtitleParts.removeWhere(
        (p) => _normOrg(p) == g || _cleanOrg(p) == groupLabel,
      );
    }
    final role = subtitleParts.isEmpty ? '' : subtitleParts.first;
    final initial = contact.displayName.isNotEmpty
        ? contact.displayName.trim().characters.first
        : (contact.username.isNotEmpty
            ? contact.username.trim().characters.first
            : '?');

    void toggle() {
      if (!isValid) return;
      setState(() {
        if (isSelected) {
          _selected.remove(contact);
        } else {
          _selected.add(contact);
        }
      });
    }

    final tile = InkWell(
      onTap: isValid ? toggle : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.fromLTRB(nested ? 12 : 10, 8, 8, 8),
        color: isSelected
            ? AppColor.primaryColor.withValues(alpha: isDark ? 0.16 : 0.07)
            : Colors.transparent,
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isValid ? _avatarColor(initial) : Colors.grey.shade300,
                border: isSelected
                    ? Border.all(color: Colors.white, width: 1.5)
                    : null,
              ),
              child: Center(
                child: Text(
                  initial,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    contact.displayName.isEmpty
                        ? contact.username
                        : contact.displayName,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isValid
                          ? (isDark ? Colors.white : const Color(0xFF0F172A))
                          : Colors.grey,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    !isValid
                        ? 'اسم المستخدم غير صالح للإرسال'
                        : [
                            if (contact.username.isNotEmpty)
                              '@${contact.username}',
                            if (role.isNotEmpty) role,
                          ].join('  ·  '),
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      color: !isValid
                          ? AppColor.errorColor
                          : (isDark
                              ? Colors.white54
                              : const Color(0xFF64748B)),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IgnorePointer(
              child: _buildCheck(
                value: isSelected,
                enabled: isValid,
                onTap: () {},
              ),
            ),
          ],
        ),
      ),
    );

    if (nested) {
      return Column(
        children: [
          tile,
          if (showDivider)
            Divider(
              height: 1,
              indent: 56,
              color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
            ),
        ],
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        color: isSelected
            ? AppColor.primaryColor.withValues(alpha: isDark ? 0.16 : 0.07)
            : (isDark ? const Color(0xFF1E293B) : Colors.white),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSelected
              ? AppColor.primaryColor
              : (isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: tile,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final validContacts =
        widget.contacts.where((c) => c.hasValidUsername).toList();
    final filtered = _filteredContacts;
    final internal = filtered.where(_isInternal).toList();
    final others = filtered.where((c) => !_isInternal(c)).toList();
    final shown = _tabIndex == 0 ? internal : others;
    final panelColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final lineColor = isDark ? Colors.white10 : const Color(0xFFE2E8F0);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact =
              constraints.maxHeight < 520 || constraints.maxWidth < 420;
          final logoSize = compact ? 44.0 : 60.0;
          final gap = compact ? 8.0 : 14.0;
          final showSearch = widget.contacts.length > 2;
          final showSelectAll = shown.isNotEmpty;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: logoSize,
                    height: logoSize,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: lineColor),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Transform.scale(
                      scale: 1.55,
                      child: Image.asset(
                        'assets/icons/tbadol/tbadol1.jpeg',
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.high,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'مشاركة عبر تبادل',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: compact ? 18 : 20,
                            fontWeight: FontWeight.w800,
                            height: 1.25,
                            color:
                                isDark ? Colors.white : AppColor.primaryColor,
                          ),
                        ),
                        if (!compact) ...[
                          const SizedBox(height: 2),
                          Text(
                            'اختر المستلمين من القائمة',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              height: 1.35,
                              color: isDark
                                  ? Colors.white60
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: _selected.isEmpty
                          ? (isDark ? Colors.white10 : const Color(0xFFE2E8F0))
                          : AppColor.primaryColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${_selected.length}/${validContacts.length}',
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _selected.isEmpty
                            ? (isDark
                                ? Colors.white54
                                : const Color(0xFF64748B))
                            : AppColor.primaryColor,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: gap),
              if (showSearch) ...[
                Container(
                  height: compact ? 48 : 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: panelColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: lineColor),
                  ),
                  child: TextField(
                    controller: _searchController,
                    focusNode: _searchFocus,
                    onChanged: (val) => setState(() => _searchQuery = val),
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.search,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'بحث بالاسم أو الجهة...',
                      hintStyle: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        color:
                            isDark ? Colors.white38 : const Color(0xFF94A3B8),
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: isDark ? Colors.white54 : AppColor.primaryColor,
                      ),
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                                _searchFocus.requestFocus();
                              },
                            )
                          : null,
                      suffixIconConstraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 8,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: compact ? 8 : 10),
              ],
              _buildTabs(
                isDark,
                others.length,
                internal.length,
                compact: compact,
              ),
              if (showSelectAll) ...[
                const SizedBox(height: 6),
                _buildSelectAllRow(shown, isDark),
              ],
              const SizedBox(height: 8),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: panelColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: lineColor),
                  ),
                  child: shown.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.group_off_outlined,
                                  size: compact ? 28 : 36,
                                  color: isDark
                                      ? Colors.white30
                                      : const Color(0xFF94A3B8),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _searchQuery.trim().isEmpty
                                      ? 'لا توجد جهات في هذا التبويب'
                                      : 'لا توجد نتائج مطابقة للبحث',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 14,
                                    color: isDark
                                        ? Colors.white54
                                        : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : RawScrollbar(
                          thumbColor:
                              AppColor.primaryColor.withValues(alpha: 0.35),
                          radius: const Radius.circular(4),
                          thickness: 4,
                          child: _buildContactsList(shown, isDark),
                        ),
                ),
              ),
              SizedBox(height: gap),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: widget.onCancel ??
                          () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.symmetric(
                          vertical: compact ? 10 : 12,
                        ),
                        side: BorderSide(color: lineColor),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'إلغاء',
                          maxLines: 1,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w800,
                            fontSize: compact ? 14 : 15,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF475569),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: _selected.isEmpty
                          ? null
                          : () {
                              final chosen = _selected.toList();
                              debugPrint(
                                  '\n🔘 [TABADOL DEBUG] تم الضغط على زر "إرسال لتبادل" في النافذة:');
                              debugPrint(
                                  '   - عدد جهات الاتصال المحددة: ${chosen.length}');
                              for (var i = 0; i < chosen.length; i++) {
                                debugPrint(
                                    '   [$i] @${chosen[i].username} (${chosen[i].displayName})');
                              }
                              if (widget.onSend != null) {
                                widget.onSend!(chosen);
                              } else {
                                Navigator.of(context).pop(chosen);
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColor.primaryColor,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: isDark
                            ? Colors.white10
                            : const Color(0xFFE2E8F0),
                        disabledForegroundColor: isDark
                            ? Colors.white38
                            : const Color(0xFF94A3B8),
                        padding: EdgeInsets.symmetric(
                          vertical: compact ? 10 : 12,
                        ),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _selected.isEmpty
                              ? 'إرسال لتبادل'
                              : 'إرسال (${_selected.length})',
                          maxLines: 1,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w800,
                            fontSize: compact ? 14 : 15,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
