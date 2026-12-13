import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/api/i_api_service.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/view/widgets/voice_to_text_button.dart';

/// حوار ملاحظات أرشيف الصادر — جلب + إضافة عبر getComments / saveComments.
class SaderArchiveNotesDialog extends StatefulWidget {
  const SaderArchiveNotesDialog({
    super.key,
    required this.documentId,
  });

  final String documentId;

  static Future<void> show(
    BuildContext context, {
    required String documentId,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => SaderArchiveNotesDialog(documentId: documentId),
    );
  }

  @override
  State<SaderArchiveNotesDialog> createState() =>
      _SaderArchiveNotesDialogState();
}

class _SaderArchiveNotesDialogState extends State<SaderArchiveNotesDialog> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _dep;
  List<Map<String, dynamic>> _notes = [];

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final dep = _readBranchCode();
    if (dep == null || dep.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'كود الفرع غير متوفر — أعد تسجيل الدخول';
      });
      return;
    }
    _dep = dep;
    await _loadNotes();
  }

  String? _readBranchCode() {
    try {
      final prefs = Get.find<MyServices>().sharedPreferences;
      final loginUserJson = prefs.getString('login_user');
      if (loginUserJson == null || loginUserJson.isEmpty) return null;
      final loginUser = Map<String, dynamic>.from(
        jsonDecode(loginUserJson) as Map,
      );
      return RealApiMapper.readLoginUserContext(loginUser)?['branch_code'];
    } catch (_) {
      return null;
    }
  }

  bool get _isOnline =>
      Get.isRegistered<ConnectionService>() &&
      Get.find<ConnectionService>().isOnline;

  Future<void> _loadNotes() async {
    final dep = _dep;
    if (dep == null || dep.isEmpty) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    if (!_isOnline) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'لا يوجد اتصال بالإنترنت';
      });
      return;
    }

    final api = Get.find<IApiService>();
    final result = await api.getArchiveComments(
      docId: widget.documentId,
      dep: dep,
    );

    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _loading = false;
        _error = result.error ?? 'فشل تحميل الملاحظات';
      });
      return;
    }

    setState(() {
      _notes = result.data ?? [];
      _loading = false;
    });
  }

  Future<void> _saveNote() async {
    final message = _messageController.text.trim();
    final dep = _dep;
    if (message.isEmpty) {
      showStatusSnackbar('تنبيه', 'اكتب الملاحظة أولاً', isSuccess: false);
      return;
    }
    if (dep == null || dep.isEmpty) {
      showStatusSnackbar('خطأ', 'كود الفرع غير متوفر', isSuccess: false);
      return;
    }
    if (!_isOnline) {
      showStatusSnackbar('خطأ', 'لا يوجد اتصال بالإنترنت', isSuccess: false);
      return;
    }

    setState(() => _saving = true);
    final api = Get.find<IApiService>();
    final result = await api.saveArchiveComment(
      docId: widget.documentId,
      dep: dep,
      message: message,
    );

    if (!mounted) return;
    setState(() => _saving = false);

    if (!result.isSuccess) {
      showStatusSnackbar(
        'خطأ',
        result.error ?? 'فشل تسجيل الملاحظة',
        isSuccess: false,
      );
      return;
    }

    _messageController.clear();
    showStatusSnackbar(
      'تم',
      result.data ?? 'تم تسجيل الملاحظات',
    );
    await _loadNotes();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1E3A4A) : Colors.white;
    final muted = isDark ? Colors.white70 : Colors.grey[700];

    return Dialog(
      backgroundColor: surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: MediaQuery.of(context).size.height * 0.82,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.sticky_note_2_outlined,
                      color: AppColor.primaryColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'ملاحظات المكاتبة',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Cairo',
                        color: isDark ? Colors.white : AppColor.primaryColor,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _loading || _saving ? null : _loadNotes,
                    tooltip: 'تحديث',
                    icon: const Icon(Icons.refresh),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(child: _buildNotesBody(isDark, muted)),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      enabled: !_saving && _dep != null,
                      minLines: 2,
                      maxLines: 4,
                      textInputAction: TextInputAction.newline,
                      decoration: InputDecoration(
                        hintText: 'اكتب ملاحظة جديدة...',
                        filled: true,
                        fillColor: isDark
                            ? const Color(0xFF243B4D)
                            : Colors.grey.shade50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: VoiceToTextButton(
                      enabled: !_saving && _dep != null,
                      onTranscript: (text) {
                        appendVoiceTranscript(_messageController, text);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: _saving || _dep == null ? null : _saveNote,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColor.primaryColor,
                    foregroundColor: Colors.white,
                  ),
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(
                    _saving ? 'جاري الحفظ...' : 'حفظ الملاحظة',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNotesBody(bool isDark, Color? muted) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColor.errorColor, fontFamily: 'Cairo'),
            ),
            const SizedBox(height: 12),
            TextButton(onPressed: _loadNotes, child: const Text('إعادة المحاولة')),
          ],
        ),
      );
    }
    if (_notes.isEmpty) {
      return Center(
        child: Text(
          'لا توجد ملاحظات بعد',
          style: TextStyle(color: muted, fontFamily: 'Cairo', fontSize: 16),
        ),
      );
    }

    return ListView.separated(
      controller: _scrollController,
      itemCount: _notes.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final note = _notes[index];
        final text = note['NOTES']?.toString().trim() ?? '';
        final officer = note['OFF_NAME']?.toString().trim() ?? '';
        final date = note['NOTE_DATE']?.toString().trim() ?? '';
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF243B4D) : Colors.grey.shade50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark ? Colors.white12 : Colors.grey.shade200,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      officer.isEmpty ? '—' : officer,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Cairo',
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ),
                  if (date.isNotEmpty)
                    Text(
                      date,
                      style: TextStyle(
                        fontSize: 13,
                        color: muted,
                        fontFamily: 'Cairo',
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                text.isEmpty ? '—' : text,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.35,
                  fontFamily: 'Cairo',
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
