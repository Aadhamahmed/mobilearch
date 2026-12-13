import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/model/document_model.dart';
import 'package:newmsdcarcheive/view/widgets/voice_to_text_button.dart';
import 'document_action_dialog_style.dart';

class TasheratDialog extends StatefulWidget {
  final DocumentDetailsControllerWared? controller;
  final DocumentModel? currentDocument;
  final String? currentTasheratText; // Add current tasherat text parameter

  const TasheratDialog(
      {super.key,
      this.controller,
      this.currentDocument,
      this.currentTasheratText});

  @override
  State<TasheratDialog> createState() => _TasheratDialogState();
}

class _TasheratDialogState extends State<TasheratDialog>
    with SingleTickerProviderStateMixin {
  final SqlDb _db = SqlDb();

  // Data lists
  List<Map<String, dynamic>> tasheratList = [];
  List<Map<String, dynamic>> selectedTasherat = [];
  bool isLoading = false;

  // Add new tasherat form
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String searchQuery = '';

  // Map to store text controllers for each tasherat item
  final Map<String, TextEditingController> _textControllers = {};
  final Map<String, FocusNode> _focusNodes = {};
  final Map<String, GlobalKey> _itemKeys = {};

  bool _followUpEnabled = false;
  DateTime? _followUpDate;

  /// مفتاح ثابت لكل تأشيرة — من SQLite `id` أو من `tasherat_code` في الـ cache.
  String _tasheratKey(Map<String, dynamic> tasherat) {
    final id = tasherat['id'];
    if (id != null) return 'id:$id';
    final code = tasherat['tasherat_code']?.toString().trim() ?? '';
    if (code.isNotEmpty) return 'code:$code';
    return 'text:${_getOriginalText(tasherat)}';
  }

  bool _isSameTasherat(
    Map<String, dynamic> a,
    Map<String, dynamic> b,
  ) =>
      _tasheratKey(a) == _tasheratKey(b);

  @override
  void initState() {
    super.initState();
    widget.controller?.getManagerLevel();
    _loadFollowUp();
    _loadTasherat().then((_) {
      _loadExistingTasherat().then((_) {
        if (!_restoreSelectionFromController()) {
          _parseAndSelectCurrentTasherat();
        } else {
          _restoreAdditionalTextFromCurrent();
        }
        _persistSelectionToController();
      });
    });
  }

  String? get _currentDocumentId => widget.currentDocument?.documentId;

  void _persistSelectionToController() {
    final controller = widget.controller;
    final docId = _currentDocumentId;
    if (controller == null || docId == null || docId.isEmpty) return;
    controller.persistTasheratSelectionFor(
      docId,
      selectedTasherat.where((item) => item['is_custom'] != true).map((item) {
        final copy = Map<String, dynamic>.from(item);
        final extra = _getTextController(_tasheratKey(copy)).text;
        if (extra.trim().isEmpty) {
          copy.remove('additionalText');
        } else {
          copy['additionalText'] = extra;
        }
        return copy;
      }).toList(),
    );
  }

  /// يرجع true لو فيه اختيار محفوظ على الـ controller.
  bool _restoreSelectionFromController() {
    final controller = widget.controller;
    final docId = _currentDocumentId;
    if (controller == null || docId == null || docId.isEmpty) return false;

    final stored = controller.tasheratSelectionFor(docId);
    if (stored.isEmpty) return false;
    if (!mounted) return false;

    setState(() {
      selectedTasherat =
          stored.where((item) => item['is_custom'] != true).map((item) {
        final copy = Map<String, dynamic>.from(item);
        final extra = copy['additionalText']?.toString() ?? '';
        _getTextController(_tasheratKey(copy)).text = extra;
        return copy;
      }).toList();
    });
    return true;
  }

  /// اللي اتكتب أو اتقال جنب التأشيرة، من غير نص التأشيرة الأصلي.
  String? _extraAfterOriginal(String textLine, String originalText) {
    final line = textLine.trim();
    final original = originalText.trim();
    if (line.isEmpty || original.isEmpty) return null;
    if (line == original) return '';
    if (!line.startsWith(original)) return null;
    var extra = line.substring(original.length);
    if (extra.startsWith(' ')) extra = extra.substring(1);
    return extra;
  }

  /// يرجّع نص الصندوق من التأشيرة اللي على الورقة.
  void _restoreAdditionalTextFromCurrent() {
    final raw = widget.currentTasheratText;
    if (raw == null || raw.trim().isEmpty || selectedTasherat.isEmpty) return;

    for (final textLine in raw.split('\n')) {
      for (final tasherat in selectedTasherat) {
        final extra = _extraAfterOriginal(textLine, _getOriginalText(tasherat));
        if (extra == null) continue;
        final key = _tasheratKey(tasherat);
        final controller = _getTextController(key);
        if (extra.isNotEmpty && controller.text.trim().isEmpty) {
          controller.text = extra;
          tasherat['additionalText'] = extra;
        }
        break;
      }
    }
  }

  void _persistFollowUpToController() {
    final controller = widget.controller;
    final docId = _currentDocumentId;
    if (controller == null || docId == null || docId.isEmpty) return;
    controller.persistFollowUpFor(
      docId,
      enabled: _followUpEnabled,
      date: _followUpEnabled && _followUpDate != null
          ? _formatFollowUpDate(_followUpDate!)
          : null,
    );
  }

  void _loadFollowUp() {
    final controller = widget.controller;
    final docId = _currentDocumentId;
    if (controller != null && docId != null && docId.isNotEmpty) {
      final draft = controller.followUpDraftFor(docId);
      if (draft != null) {
        _followUpEnabled = draft.enabled;
        _followUpDate = _parseFollowUpDate(draft.date);
        if (_followUpEnabled && _followUpDate == null) {
          _followUpDate = DateTime.now();
        }
        return;
      }
    }
    _loadFollowUpFromDocument();
  }

  DateTime? _parseFollowUpDate(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return null;
    final parts = value.split(RegExp(r'[/-]'));
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  void _loadFollowUpFromDocument() {
    final doc = widget.currentDocument;
    if (doc == null) return;
    _followUpEnabled = doc.followUpFlag == 1;
    if (!_followUpEnabled) return;
    _followUpDate = _parseFollowUpDate(doc.followUpDate) ?? DateTime.now();
  }

  String _formatFollowUpDate(DateTime date) {
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '${date.year}/$m/$d';
  }

  Future<void> _pickFollowUpDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _followUpDate ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
      locale: const Locale('ar'),
      cancelText: 'إلغاء',
      confirmText: 'موافق',
    );
    if (picked == null) return;
    setState(() {
      _followUpDate = picked;
    });
    _persistFollowUpToController();
  }

  @override
  void dispose() {
    _persistFollowUpToController();
    _persistSelectionToController();
    _searchController.dispose();
    _scrollController.dispose();
    // Dispose all text controllers and focus nodes
    for (var controller in _textControllers.values) {
      controller.dispose();
    }
    for (var focusNode in _focusNodes.values) {
      focusNode.dispose();
    }
    super.dispose();
  }

  Future<void> _loadExistingTasherat() async {
    if (widget.controller == null || widget.currentDocument == null) {
      return;
    }

    try {
      // Get manager level
      final managerLevel = widget.controller!.managerLevel.value;

      String existingNote = '';

      if (managerLevel == '1') {
        // Manager level 1 - get manager_note
        existingNote = widget.currentDocument!.managerNotes;
      } else if (managerLevel == '2') {
        // Manager level 2 - get deputy_notes
        existingNote = widget.currentDocument!.deputyNotes;
      }

      // If there's an existing note, add it to the beginning of the list
      if (existingNote.isNotEmpty &&
          existingNote != 'null' &&
          existingNote != 'تأشيرة') {
        // Create a special tasherat entry for the existing note
        final existingTasherat = {
          'id': -1, // Special ID to distinguish from regular tasherat
          'tasherat_content': existingNote,
          'is_existing': true, // Flag to identify this as an existing note
        };

        // Add to the beginning of the list
        setState(() {
          // Create a new mutable list to avoid read-only errors
          tasheratList = [existingTasherat, ...tasheratList];
        });
      }
    } catch (e) {}
  }

  // Parse current tasherat text and pre-select matching items
  void _parseAndSelectCurrentTasherat() {
    if (widget.currentTasheratText == null ||
        widget.currentTasheratText!.isEmpty) {
      return;
    }

    try {
      // Split the current text by newlines to get individual tasherat items
      final currentTextLines = widget.currentTasheratText!.split('\n');

      setState(() {
        // Clear current selection
        selectedTasherat.clear();

        // For each line in the current text, find matching tasherat items
        for (String textLine in currentTextLines) {
          textLine = textLine.trim();
          if (textLine.isEmpty) continue;

          // Try to find exact matches first
          for (var tasherat in tasheratList) {
            final originalText = _getOriginalText(tasherat);
            if (originalText == textLine) {
              // Exact match found
              if (!selectedTasherat
                  .any((item) => _isSameTasherat(item, tasherat))) {
                selectedTasherat.add(Map<String, dynamic>.from(tasherat));
              }
              break;
            }
          }

          for (var tasherat in tasheratList) {
            final originalText = _getOriginalText(tasherat);
            final extra = _extraAfterOriginal(textLine, originalText);
            if (extra == null) continue;
            if (!selectedTasherat
                .any((item) => _isSameTasherat(item, tasherat))) {
              final copy = Map<String, dynamic>.from(tasherat);
              if (extra.isNotEmpty) copy['additionalText'] = extra;
              selectedTasherat.add(copy);
            }
            if (extra.isNotEmpty) {
              final selected = selectedTasherat
                  .firstWhere((item) => _isSameTasherat(item, tasherat));
              selected['additionalText'] = extra;
              final controller = _getTextController(_tasheratKey(selected));
              if (controller.text.trim().isEmpty) {
                controller.text = extra;
              }
            }
            break;
          }
        }
      });

      _persistSelectionToController();
    } catch (e) {}
  }

  // Load tasherat from DefinitionCache (online) or SQLite (offline)
  Future<void> _loadTasherat() async {
    setState(() {
      isLoading = true;
    });

    try {
      List<Map<String, dynamic>> loaded;
      if (widget.controller != null) {
        await widget.controller!.loadTasherat();
        loaded = widget.controller!.tasheratList
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      } else {
        final result = await _db.readData(
          'SELECT * FROM tasherat ORDER BY id ASC',
        );
        loaded = List<Map<String, dynamic>>.from(
          result.map((e) => Map<String, dynamic>.from(e)),
        );
      }
      setState(() {
        tasheratList = loaded;
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        isLoading = false;
      });
      showStatusSnackbar(
        'خطأ',
        'حدث خطأ أثناء تحميل التأشيرات',
        isSuccess: false,
        isBottom: true,
      );
    }
  }

  // Get or create text controller for a tasherat item
  TextEditingController _getTextController(String key) {
    if (!_textControllers.containsKey(key)) {
      _textControllers[key] = TextEditingController();
    }
    return _textControllers[key]!;
  }

  GlobalKey _getItemKey(String key) {
    return _itemKeys.putIfAbsent(key, GlobalKey.new);
  }

  FocusNode _getFocusNode(String key) {
    if (!_focusNodes.containsKey(key)) {
      final node = FocusNode();
      node.addListener(() {
        if (node.hasFocus) {
          _ensureItemVisible(key);
        }
      });
      _focusNodes[key] = node;
    }
    return _focusNodes[key]!;
  }

  void _ensureItemVisible(String key) {
    void scrollToItem() {
      final ctx = _itemKeys[key]?.currentContext;
      if (ctx == null || !ctx.mounted) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
        alignment: 0.2,
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      scrollToItem();
      // إعادة بعد انتهاء انيميشن الكيبورد
      Future.delayed(const Duration(milliseconds: 320), () {
        if (!mounted) return;
        scrollToItem();
      });
    });
  }

  // Get the original text for a tasherat item
  String _getOriginalText(Map<String, dynamic> tasherat) {
    return tasherat['tasherat_name'] ??
        tasherat['tasherat_content'] ??
        tasherat['text'] ??
        '';
  }

  // Toggle tasherat selection - newly selected item appears at the top
  void _toggleTasheratSelection(Map<String, dynamic> tasherat) {
    setState(() {
      if (selectedTasherat.any((item) => _isSameTasherat(item, tasherat))) {
        selectedTasherat.removeWhere((item) => _isSameTasherat(item, tasherat));
      } else {
        selectedTasherat.insert(0, Map<String, dynamic>.from(tasherat));
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            0.0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      }
    });
    _persistSelectionToController();
  }

  bool _isTasheratSelected(Map<String, dynamic> tasherat) {
    return selectedTasherat.any((item) => _isSameTasherat(item, tasherat));
  }

  // Get selected tasherat count
  bool get hasSelection => selectedTasherat.isNotEmpty;

  Future<void> _handleDialogDismiss() async {
    final result = _formatSelectedTasherat();
    _persistFollowUpToController();
    _persistSelectionToController();
    Navigator.pop(context, {
      'text': result,
      'followUp': _followUpEnabled && _followUpDate != null,
      'followUpDate': _followUpEnabled && _followUpDate != null
          ? _formatFollowUpDate(_followUpDate!)
          : null,
    });
  }

  // Format selected tasherat into savable text
  void _updateTasheratText(String tasheratKey, String additionalText) {
    setState(() {
      final index = selectedTasherat
          .indexWhere((item) => _tasheratKey(item) == tasheratKey);
      if (index != -1) {
        selectedTasherat[index]['additionalText'] = additionalText;
      }
    });
    _persistSelectionToController();
  }

  String _formatSelectedTasherat() {
    if (selectedTasherat.isEmpty) return '';

    List<String> resultParts = [];

    // Add selected tasherat items with their additional text
    for (int i = 0; i < selectedTasherat.length; i++) {
      final tasherat = selectedTasherat[i];
      final originalText = _getOriginalText(tasherat);
      final additionalText =
          _getTextController(_tasheratKey(tasherat)).text.trim();

      if (additionalText.isNotEmpty) {
        // Combine original text with additional text
        resultParts.add('$originalText $additionalText');
      } else {
        // Just use original text if no additional text
        resultParts.add(originalText);
      }
    }

    return resultParts.join('\n');
  }

  // Filter tasherat based on search query, with selected items appearing at the top
  List<Map<String, dynamic>> get filteredTasherat {
    List<Map<String, dynamic>> baseList;
    if (searchQuery.isEmpty) {
      baseList = List.from(tasheratList);
    } else {
      final searchLower = searchQuery.toLowerCase();
      baseList = tasheratList.where((item) {
        final name = item['tasherat_name']?.toString().toLowerCase() ?? '';
        final content = item['tasherat_content']?.toString().toLowerCase() ?? '';
        final text = item['text']?.toString().toLowerCase() ?? '';

        return name.contains(searchLower) ||
            content.contains(searchLower) ||
            text.contains(searchLower);
      }).toList();
    }

    final selectedItems = <Map<String, dynamic>>[];
    for (final sel in selectedTasherat) {
      for (final item in baseList) {
        if (_isSameTasherat(item, sel)) {
          selectedItems.add(item);
          break;
        }
      }
    }
    final unselectedItems =
        baseList.where((item) => !_isTasheratSelected(item)).toList();

    return [...selectedItems, ...unselectedItems];
  }

  @override
  Widget build(BuildContext context) {
    final style = DocumentActionDialogStyle.of(context);

    return WillPopScope(
      onWillPop: () async {
        await _handleDialogDismiss();
        return false;
      },
      child: Dialog(
        backgroundColor: style.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Container(
          width: Get.width * 0.8,
          height: Get.height * 0.7,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: style.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              // Header: العنوان + متابعة | علامة الإغلاق في الطرف زي الأول
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(Icons.note_alt, size: 30, color: style.accent),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'عرض التأشيرات',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: style.primaryText,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '(${selectedTasherat.length}/${filteredTasherat.length})',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: style.secondaryText,
                          ),
                        ),
                        const SizedBox(width: 12),
                        _buildFollowUpHeaderControls(style),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: style.secondaryText),
                    onPressed: () async {
                      await _handleDialogDismiss();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Search bar
              TextField(
                controller: _searchController,
                onChanged: (value) {
                  setState(() {
                    searchQuery = value;
                  });
                },
                style: TextStyle(color: style.primaryText),
                decoration: style.searchDecoration(hint: 'ابحث في التأشيرات...'),
              ),
              const SizedBox(height: 16),
              // Tab Content — القائمة تاخد المساحة الكاملة
              Expanded(child: _buildViewTab(style)),
            ],
          ),
        ),
      ),
    );
  }

  /// متابعة + التاريخ مضغوطين بجوار العنوان (التاريخ على يسار «متابعة»).
  Widget _buildFollowUpHeaderControls(DocumentActionDialogStyle style) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: style.subtleFill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: style.borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // في RTL: العنصر الأول يمينًا — متابعة ثم التاريخ على يسارها
          Checkbox(
            value: _followUpEnabled,
            activeColor: style.accent,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            onChanged: (value) {
              setState(() {
                _followUpEnabled = value ?? false;
                if (_followUpEnabled) {
                  _followUpDate ??= DateTime.now();
                } else {
                  _followUpDate = null;
                }
              });
              _persistFollowUpToController();
            },
          ),
          Text(
            'متابعة',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: style.primaryText,
            ),
          ),
          if (_followUpEnabled) ...[
            const SizedBox(width: 8),
            InkWell(
              onTap: _pickFollowUpDate,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: style.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: style.borderColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.calendar_month,
                        color: style.accent, size: 18),
                    const SizedBox(width: 6),
                    Text(
                      _formatFollowUpDate(
                        _followUpDate ?? DateTime.now(),
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: style.primaryText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildViewTab(DocumentActionDialogStyle style) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (filteredTasherat.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.note_alt_outlined,
              size: 80,
              color: style.secondaryText,
            ),
            const SizedBox(height: 20),
            Text(
              searchQuery.isEmpty ? 'لا توجد تأشيرات' : 'لا توجد نتائج للبحث',
              style: TextStyle(
                fontSize: 18,
                color: style.secondaryText,
              ),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      controller: _scrollController,
      itemCount: filteredTasherat.length,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(bottom: 12),
      itemBuilder: (context, index) {
        final tasherat = filteredTasherat[index];
        final isSelected = _isTasheratSelected(tasherat);
        final originalText = _getOriginalText(tasherat);
        final tasheratKey = _tasheratKey(tasherat);
        final textController = _getTextController(tasheratKey);
        final focusNode = _getFocusNode(tasheratKey);
        final itemKey = _getItemKey(tasheratKey);

        return Container(
          key: itemKey,
          margin: EdgeInsets.symmetric(
            vertical: isSelected ? 4 : 2,
            horizontal: 8,
          ),
          decoration: BoxDecoration(
            color:
                isSelected ? style.accent.withOpacity(0.15) : style.subtleFill,
            border: Border.all(
              color: isSelected ? style.accent : style.borderColor,
              width: isSelected ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _toggleTasheratSelection(tasherat),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: isSelected ? 8 : 4,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Checkbox(
                      value: isSelected,
                      activeColor: style.accent,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                      onChanged: (val) => _toggleTasheratSelection(tasherat),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (isSelected) ...[
                          // العنوان/اسم التأشيرة: في المنتصف رأسياً ويلتف في سطر جديد إذا كان طويلاً
                          Expanded(
                            flex: 2,
                            child: Container(
                              alignment: AlignmentDirectional.centerStart,
                              padding: const EdgeInsetsDirectional.only(
                                end: 12,
                              ),
                              child: Text(
                                originalText,
                                textAlign: TextAlign.right,
                                maxLines: 3,
                                softWrap: true,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: style.accent,
                                ),
                              ),
                            ),
                          ),
                          // مربع الكتابة والميكروفون: واخد مساحة أوسع (flex: 7) والمايك في المنتصف رأسياً
                          Expanded(
                            flex: 7,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: textController,
                                    focusNode: focusNode,
                                    enabled: true,
                                    maxLines: 3,
                                    textAlign: TextAlign.right,
                                    textAlignVertical: TextAlignVertical.top,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: style.primaryText,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: originalText,
                                      hintStyle: TextStyle(
                                        color: style.secondaryText,
                                        fontSize: 15,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(8),
                                        borderSide: BorderSide(
                                            color: style.borderColor),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(8),
                                        borderSide: BorderSide(
                                            color: style.borderColor),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(8),
                                        borderSide:
                                            BorderSide(color: style.accent),
                                      ),
                                      contentPadding: const EdgeInsets.all(10),
                                      filled: true,
                                      fillColor: style.surface,
                                    ),
                                    onTap: () =>
                                        _ensureItemVisible(tasheratKey),
                                    onChanged: (value) {
                                      _updateTasheratText(tasheratKey, value);
                                    },
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    start: 6,
                                  ),
                                  child: VoiceToTextButton(
                                    compact: true,
                                    showLabel: false,
                                    onTranscript: (text) {
                                      appendVoiceTranscript(
                                        textController,
                                        text,
                                      );
                                      _updateTasheratText(
                                        tasheratKey,
                                        textController.text,
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          Text(
                            originalText,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: style.primaryText,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
