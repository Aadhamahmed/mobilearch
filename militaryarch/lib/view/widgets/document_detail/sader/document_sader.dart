// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_sader.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/model/document_model._sader.dart';
import 'package:newmsdcarcheive/view/screen/document_details_page_sader.dart';
import 'package:newmsdcarcheive/view/screen/document_fullscreen_work_page_sader.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/custom_image_button.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/tabadol_share_helper.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/stroke_rendering.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/sader/pdf_tab_combined_sader.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/sader/sader_archive_notes_dialog.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/view/widgets/voice_to_text_button.dart';
import 'package:newmsdcarcheive/core/voice/voice_transcription_service.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/services/workflow_tour_service.dart';

class DocumentSader extends StatefulWidget {
  const DocumentSader({
    super.key,
    required this.controller,
  });

  final DocumentDetailsControllerSader controller;

  @override
  State<DocumentSader> createState() => _DocumentSaderState();
}

class _DocumentSaderState extends State<DocumentSader> {
  WorkflowTourService get tourService => Get.isRegistered<WorkflowTourService>()
      ? Get.find<WorkflowTourService>()
      : Get.put(WorkflowTourService());

  // Reference to the PdfTabCombined state to access its methods
  final GlobalKey<PdfTabCombinedSaderState> _pdfTabKey =
      GlobalKey<PdfTabCombinedSaderState>();

  // Drawing mode state
  bool _isDrawingMode = false;
  bool _isMarkerMode = false;
  bool _isSignatureMode = false;
  bool _isEraserMode = false;
  bool _hasDrawing = false;
  bool _hasUnsavedChanges = false;
  bool _hasSignature = false;
  bool _hasVoiceNote = false;

  /// Locked when fully approved (تم التصديق).
  bool get _currentDocLocked {
    final idx = widget.controller.currentDocumentIndex.value;
    if (idx >= widget.controller.documents.length) return true;
    return widget.controller.documents[idx].isConfirmed == 2;
  }

  bool get _canReturnToSpecialist => !_currentDocLocked;

  bool get _penToolActive => _isDrawingMode && !_isMarkerMode;
  bool get _markerToolActive => _isDrawingMode && _isMarkerMode;

  /// هل يمكن التراجع عن آخر خط بالقلم؟
  bool get _canUndoPenLine {
    if (_currentDocLocked) return false;
    final pdfState = _pdfTabKey.currentState;
    if (pdfState == null) return false;
    try {
      return pdfState.signatureLines
          .any((l) => l.pageNumber == pdfState.pdfViewerController.pageNumber);
    } catch (_) {
      return pdfState.signatureLines.isNotEmpty;
    }
  }

  // Method to handle state changes from PdfTabCombined
  void _handlePdfTabStateChange() {
    setState(() {
      if (_pdfTabKey.currentState != null) {
        _isDrawingMode = _pdfTabKey.currentState!.isDrawingMode;
        _isMarkerMode = _pdfTabKey.currentState!.isMarkerMode;
        _isSignatureMode = _pdfTabKey.currentState!.isSignatureMode;
        _isEraserMode = _pdfTabKey.currentState!.isEraserMode;
        _hasDrawing = _pdfTabKey.currentState!.hasPendingDrawings() ||
            _pdfTabKey.currentState!.signatureLines.isNotEmpty;
        _hasSignature = _pdfTabKey.currentState!.hasPendingSignature();
        _hasVoiceNote = _pdfTabKey.currentState!.hasVisibleVoiceNote;
        _hasUnsavedChanges = _pdfTabKey.currentState!.hasUnsavedChanges();

        if (!_pdfTabKey.currentState!.isDrawingMode &&
            !_pdfTabKey.currentState!.isSignatureMode) {
          _isEraserMode = false;
          if (!_pdfTabKey.currentState!.signatureLines.isNotEmpty &&
              !_pdfTabKey.currentState!.hasPendingDrawings()) {
            _hasDrawing = false;
          }
        }

        if (_pdfTabKey.currentState!.signatureImage == null) {
          _hasSignature = false;
          if (!_pdfTabKey.currentState!.isSignatureMode) {
            _isSignatureMode = false;
          }
        }
      }
    });
  }

  // Method to handle document status changes — navigates to next document
  void _handleDocumentStatusChange() {
    _navigateToNextDocument();
  }

  bool _isNavigatingAfterStatusChange = false;

  Future<void> _openFullscreenReader() async {
    final startDocId = widget.controller.documents.isNotEmpty
        ? widget.controller
            .documents[widget.controller.currentDocumentIndex.value].documentId
        : '';
    final startTag = widget.controller.documents.isNotEmpty
        ? (widget.controller
                .documents[widget.controller.currentDocumentIndex.value].id
                ?.toString() ??
            startDocId)
        : startDocId;

    final result = await Navigator.of(context).push<DocumentModelSader?>(
      MaterialPageRoute(
        builder: (_) => DocumentFullscreenWorkPageSader(
          controller: widget.controller,
        ),
      ),
    );

    if (!mounted) return;

    // بعد تصديق/إعادة آخر مكاتبة: ارجع لصندوق الصادر
    if (widget.controller.documents.isEmpty) {
      Navigator.of(context).pop();
      return;
    }

    try {
      await widget.controller.loadAttachments();
      _handlePdfTabStateChange();
    } catch (_) {}

    if (!mounted) return;
    if (widget.controller.documents.isEmpty) {
      Navigator.of(context).pop();
      return;
    }

    final returnedId = result?.documentId;
    if (returnedId != null &&
        returnedId.isNotEmpty &&
        startDocId.isNotEmpty &&
        returnedId != startDocId) {
      final docList = widget.controller.documents.toList();
      if (docList.isEmpty) {
        Navigator.of(context).pop();
        return;
      }
      final nextDoc = result!;

      Navigator.of(context).pop();
      Get.delete<DocumentDetailsControllerSader>(tag: startTag);

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => DocumentDetailsPageSader(
            document: nextDoc,
            documentList: docList,
          ),
        ),
      );
    }
  }

  /// بعد التصديق / الإرجاع للمختص — شيل الحالية وافتح التالية (نفس منطق Fullscreen/الوارد).
  Future<void> _navigateToNextDocument(
      {bool announceSaveSuccess = false}) async {
    if (_isNavigatingAfterStatusChange) return;
    _isNavigatingAfterStatusChange = true;

    void announce(String title, String message) {
      showStatusSnackbar(title, message, isSuccess: true);
    }

    try {
      if (!mounted) return;

      if (widget.controller.documents.isEmpty) {
        if (announceSaveSuccess) {
          announce('تم الحفظ', saveSuccessMessage(isLastInList: true));
        }
        if (mounted) Navigator.of(context).pop();
        return;
      }

      final navigator = Navigator.of(context);
      final currentDoc = widget
          .controller.documents[widget.controller.currentDocumentIndex.value];
      final currentId = currentDoc.documentId;
      final tag = currentDoc.id?.toString() ?? currentId;

      DocumentModelSader? nextDoc;
      final dbId = currentDoc.id;
      if (dbId != null) {
        nextDoc = widget.controller.goToNextDocument(currentId: dbId);
      } else {
        final idx = widget.controller.currentDocumentIndex.value;
        if (idx >= 0 && idx < widget.controller.documents.length - 1) {
          nextDoc = widget.controller.documents[idx + 1];
        }
      }

      // شيل من قائمة الجلسة قبل الفتح — زي Fullscreen والوارد
      widget.controller.removeFromCurrentNavigationList(currentId);
      final docList = widget.controller.documents.toList();

      await _pdfTabKey.currentState?.releasePdfViewerForNavigation();

      if (nextDoc == null || docList.isEmpty) {
        if (announceSaveSuccess) {
          announce('تم الحفظ', saveSuccessMessage(isLastInList: true));
        }
        navigator.pop();
        Get.delete<DocumentDetailsControllerSader>(tag: tag);
        return;
      }

      navigator.pop();
      Get.delete<DocumentDetailsControllerSader>(tag: tag);

      navigator.push(
        MaterialPageRoute(
          builder: (context) => DocumentDetailsPageSader(
            document: nextDoc!,
            documentList: docList,
          ),
        ),
      );

      if (announceSaveSuccess) {
        announce('تم الحفظ', saveSuccessMessage());
      }
    } finally {
      // لو الصفحة لسه موجودة (فشل التنقل) اسمح بمحاولة تانية
      if (mounted) {
        _isNavigatingAfterStatusChange = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final panelColor = isDark ? const Color(0xFF1E3A4A) : Colors.white;
    final panelBorder = isDark ? Colors.white24 : Colors.grey;
    return Container(
        padding: const EdgeInsets.all(8),
        margin: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: panelBorder, width: 1),
          color: panelColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Obx(
          () => widget.controller.isPdfLoading.value
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text("جاري تحميل الملفات...",
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87))
                    ],
                  ),
                )
              : widget.controller.mainDocument.isNotEmpty
                  ? widget.controller.isReadOnly
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildArchiveNotesButton(),
                            Expanded(
                              child: SizedBox(
                                height: Get.height,
                                child: PdfTabCombinedSader(
                                  key: _pdfTabKey,
                                  controller: widget.controller,
                                  onStateChanged: _handlePdfTabStateChange,
                                  onDocumentStatusChanged:
                                      _handleDocumentStatusChange,
                                  onOpenFullscreen: _openFullscreenReader,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _buildArchiveLeftTools(isDark),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildRightButtons(),
                            SizedBox(
                                height: Get.height,
                                width: Get.width * 0.76,
                                child: PdfTabCombinedSader(
                                  key: _pdfTabKey,
                                  controller: widget.controller,
                                  onStateChanged: _handlePdfTabStateChange,
                                  onDocumentStatusChanged:
                                      _handleDocumentStatusChange,
                                  onOpenFullscreen: _openFullscreenReader,
                                )),
                            _buildLeftPenButtons(),
                          ],
                        )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Image.asset(
                          'assets/icons/pdf_icon.png',
                          width: Get.width * 0.3,
                          height: Get.height * 0.15,
                        ),
                        const Text(
                          'لا يوجد ملف رئيسي لهذه المكاتبة',
                          style: TextStyle(
                            fontSize: 20,
                            color: Color(0xffc74242),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
        ));
  }

  /// أرشيف الصادر — أكشن واحد فقط: الملاحظات.
  Widget _buildArchiveNotesButton() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomImageButton(
                onPressed: () {
                  final idx = widget.controller.currentDocumentIndex.value;
                  if (idx < 0 || idx >= widget.controller.documents.length) {
                    return;
                  }
                  final docId = widget.controller.documents[idx].documentId;
                  if (docId.isEmpty) return;
                  SaderArchiveNotesDialog.show(context, documentId: docId);
                },
                imagePath: 'assets/buttons/save.png',
                icon: Icons.sticky_note_2_outlined,
                iconSize: 32,
                imageSize: 28,
                iconColor: Colors.orange.shade800,
                borderColor: Colors.orange.shade700,
                tooltipMessage: 'ادراج ملاحظات',
              ),
              const SizedBox(height: 4),
              Text(
                'ادراج ملاحظات',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.orange.shade800,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  bool get _showTabadolShare => TabadolShareHelper.isAllowedForCurrentUser();
  bool _sharingToTabadol = false;

  Future<void> _shareToTabadol() async {
    if (_sharingToTabadol) return;
    final docs = widget.controller.mainDocument;
    if (docs.isEmpty) return;
    final docData = docs.first;
    final path = docData['file_path']?.toString() ?? '';
    final docId =
        docData['id']?.toString() ?? docData['document_id']?.toString();
    final title =
        docData['subject']?.toString() ?? docData['title']?.toString();

    _sharingToTabadol = true;
    try {
      await TabadolShareHelper.shareDocument(
        context: context,
        filePath: path,
        docId: docId,
        title: title,
      );
    } finally {
      if (mounted) {
        setState(() {
          _sharingToTabadol = false;
        });
      } else {
        _sharingToTabadol = false;
      }
    }
  }

  Widget _tabadolShareButton({
    required bool enabled,
    required bool isDark,
    required Color borderColor,
  }) {
    return CustomImageButton(
      onPressed: enabled ? _shareToTabadol : null,
      imagePath: '',
      icon: Icons.share_rounded,
      iconSize: 30,
      iconColor: isDark ? Colors.white : AppColor.primaryColor,
      borderColor: borderColor,
      tooltipMessage: 'مشاركة لتبادل',
    );
  }

  /// أزرار القلم — شمال الشاشة (زي penButtons في الوارد)
  SingleChildScrollView _buildLeftPenButtons() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disabledTint = isDark ? Colors.white38 : Colors.grey.shade400;
    final idleTint = isDark ? Colors.white54 : Colors.grey;
    final penEnabled = widget.controller.mainDocument.isNotEmpty;

    return SingleChildScrollView(
      key: tourService.saderDocPenToolbarKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (_showTabadolShare) ...[
            _tabadolShareButton(
              enabled: penEnabled,
              isDark: isDark,
              borderColor: isDark ? Colors.white38 : idleTint,
            ),
            const SizedBox(height: 6),
          ],
          CustomImageButton(
            onPressed: penEnabled ? _openFullscreenReader : null,
            imagePath: '',
            icon: Icons.fullscreen,
            iconSize: 30,
            iconColor: isDark ? Colors.white : AppColor.primaryColor,
            borderColor: isDark ? Colors.white38 : idleTint,
            tooltipMessage: 'الوضع الرأسي',
          ),
          const SizedBox(height: 6),
          CustomImageButton(
            onPressed: _currentDocLocked
                ? null
                : () {
                    if (_pdfTabKey.currentState == null) return;
                    _pdfTabKey.currentState!.toggleDrawingMode();
                    setState(() {
                      _isDrawingMode = _pdfTabKey.currentState!.isDrawingMode;
                      _isMarkerMode = _pdfTabKey.currentState!.isMarkerMode;
                      _isEraserMode = _pdfTabKey.currentState!.isEraserMode;
                    });
                    _handlePdfTabStateChange();
                  },
            imagePath: 'assets/buttons/pen.png',
            imageSize: 30,
            borderColor: _currentDocLocked
                ? disabledTint
                : (_penToolActive ? Colors.blue : idleTint),
            imageColor: _currentDocLocked
                ? disabledTint
                : (_penToolActive
                    ? Colors.blue
                    : (isDark ? Colors.white : null)),
            tooltipMessage: _penToolActive
                ? 'إيقاف القلم للتمرير'
                : (_hasDrawing ? 'استكمال الكتابة بالقلم' : 'وضع القلم'),
          ),
          const SizedBox(height: 6),
          CustomImageButton(
            onPressed: _canUndoPenLine
                ? () {
                    _pdfTabKey.currentState!.undoLastPenLine();
                    _handlePdfTabStateChange();
                  }
                : null,
            isEnabled: _canUndoPenLine,
            imagePath: 'assets/buttons/undo.png',
            imageSize: 30,
            imageColor: _canUndoPenLine ? Colors.blue : disabledTint,
            borderColor: _canUndoPenLine ? Colors.blue : disabledTint,
            tooltipMessage: 'تراجع عن آخر خط بالقلم',
          ),
          // const SizedBox(height: 6),
          // CustomImageButton(
          //   onPressed: _currentDocLocked
          //       ? null
          //       : (_hasDrawing
          //           ? () {
          //               if (_pdfTabKey.currentState != null) {
          //                 _pdfTabKey.currentState!.clearAllDrawings();
          //                 setState(() {
          //                   _hasDrawing = false;
          //                   _isEraserMode = false;
          //                 });
          //                 _handlePdfTabStateChange();
          //               }
          //             }
          //           : null),
          //   imageColor: _currentDocLocked
          //       ? Colors.grey.shade300
          //       : (_hasDrawing ? null : Colors.grey),
          //   imagePath: 'assets/buttons/erase.png',
          //   imageSize: 30,
          //   borderColor: _currentDocLocked
          //       ? Colors.grey.shade300
          //       : (_hasDrawing ? Colors.red : Colors.grey),
          //   tooltipMessage: "مسح الكتابة بالقلم",
          // ),
          Obx(() {
            final isOffline = !Get.isRegistered<ConnectionService>() ||
                Get.find<ConnectionService>().currentMode.value ==
                    AppMode.offline;

            void handleMicTap() {
              final offlineNow = !Get.isRegistered<ConnectionService>() ||
                  Get.find<ConnectionService>().currentMode.value ==
                      AppMode.offline;
              if (offlineNow) {
                showStatusSnackbar(
                  'الميكروفون',
                  voiceMicOfflineMessage,
                  isSuccess: false,
                  isBottom: true,
                );
                setState(() {});
                return;
              }
              if (_currentDocLocked) return;
              _pdfTabKey.currentState?.showVoiceNoteDialog();
            }

            final micBtn = GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: handleMicTap,
              child: Opacity(
                opacity: isOffline ? 0.45 : 1.0,
                child: CustomImageButton(
                  onPressed: handleMicTap,
                  icon: Icons.mic,
                  imagePath: 'assets/buttons/pen.png',
                  imageSize: 30,
                  iconColor: isOffline
                      ? Colors.grey
                      : (_currentDocLocked
                          ? disabledTint
                          : (_hasVoiceNote
                              ? Colors.green
                              : VoiceToTextButton.micColor)),
                  borderColor: isOffline
                      ? Colors.grey.withOpacity(0.3)
                      : (_currentDocLocked
                          ? disabledTint
                          : (_hasVoiceNote
                              ? Colors.green
                              : VoiceToTextButton.micColor)),
                  tooltipMessage: isOffline
                      ? 'تأشيرة صوتية (غير متاح دون اتصال)'
                      : (_hasVoiceNote
                          ? 'تعديل التأشيرة الصوتية'
                          : 'تأشيرة صوتية'),
                ),
              ),
            );

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                if (_hasVoiceNote)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Tooltip(
                        message: 'مسح التأشيرة الصوتية',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _currentDocLocked
                              ? null
                              : () {
                                  _pdfTabKey.currentState
                                      ?.clearPlacedVoiceNote();
                                  _handlePdfTabStateChange();
                                },
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.transparent,
                              border: Border.all(width: 1, color: Colors.red),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Icon(
                              Icons.remove,
                              size: 30,
                              color: Colors.red,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      micBtn,
                    ],
                  )
                else
                  micBtn,
              ],
            );
          }),
          const SizedBox(height: 6),
          CustomImageButton(
            onPressed: _currentDocLocked
                ? null
                : () {
                    if (_pdfTabKey.currentState == null) return;
                    _pdfTabKey.currentState!.toggleMarkerMode();
                    setState(() {
                      _isDrawingMode = _pdfTabKey.currentState!.isDrawingMode;
                      _isMarkerMode = _pdfTabKey.currentState!.isMarkerMode;
                      _isEraserMode = _pdfTabKey.currentState!.isEraserMode;
                    });
                    _handlePdfTabStateChange();
                  },
            imagePath: '',
            imageSize: 30,
            borderColor: _currentDocLocked
                ? disabledTint
                : (_markerToolActive ? Colors.blue : idleTint),
            iconChild: Center(
              child: FaIcon(
                FontAwesomeIcons.highlighter,
                size: 30,
                color: _currentDocLocked
                    ? disabledTint
                    : (_markerToolActive
                        ? Colors.blue
                        : (isDark ? Colors.white : AppColor.primaryColor)),
              ),
            ),
            tooltipMessage:
                _markerToolActive ? 'إيقاف الماركر للتمرير' : 'وضع الماركر',
          ),
          const SizedBox(height: 10),
          _buildPageNavigationControls(isDark),
        ],
      ),
    );
  }

  Widget _buildArchiveLeftTools(bool isDark) {
    final idleTint = isDark ? Colors.white54 : Colors.grey;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (_showTabadolShare) ...[
            _tabadolShareButton(
              enabled: widget.controller.mainDocument.isNotEmpty,
              isDark: isDark,
              borderColor: isDark ? Colors.white38 : idleTint,
            ),
            const SizedBox(height: 10),
          ],
          CustomImageButton(
            onPressed: _openFullscreenReader,
            imagePath: '',
            icon: Icons.fullscreen,
            iconSize: 30,
            iconColor: isDark ? Colors.white : AppColor.primaryColor,
            borderColor: isDark ? Colors.white38 : idleTint,
            tooltipMessage: 'الوضع الرأسي',
          ),
          const SizedBox(height: 10),
          _buildPageNavigationControls(isDark),
        ],
      ),
    );
  }

  Widget _buildPageNavigationControls(bool isDark) {
    try {
      final pdfState = _pdfTabKey.currentState;
      if (pdfState == null || !pdfState.isPdfLoaded) {
        return const SizedBox.shrink();
      }

      final page = pdfState.currentPageNumber;
      final count = pdfState.totalPageCount;
      if (count <= 1) {
        return const SizedBox.shrink();
      }

      final canPrev = pdfState.canGoPrevPage;
      final canNext = pdfState.canGoNextPage;

      final primaryColor = isDark ? Colors.white : AppColor.primaryColor;
      final cardBg = isDark ? const Color(0xFF1E3A4A) : Colors.white;
      final borderColor = isDark ? Colors.white30 : Colors.grey.shade400;
      final disabledColor = isDark ? Colors.white24 : Colors.grey.shade300;
      final dividerColor = isDark ? Colors.white12 : Colors.grey.shade200;

      return Container(
        width: 70,
        margin: const EdgeInsets.only(top: 2),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: borderColor,
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(isDark ? 0.25 : 0.06),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Previous page button (Up arrow)
            Tooltip(
              message: 'الصفحة السابقة',
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: canPrev
                      ? () {
                          pdfState.flipPdfPageManual(next: false);
                        }
                      : null,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(8)),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.keyboard_arrow_up_rounded,
                      size: 28,
                      color: canPrev ? primaryColor : disabledColor,
                    ),
                  ),
                ),
              ),
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: dividerColor,
            ),
            // Page counter badge
            Tooltip(
              message: 'صفحة $page من $count',
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                color: isDark
                    ? Colors.white.withOpacity(0.04)
                    : Colors.grey.shade50,
                child: Text(
                  '$page / $count',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: primaryColor,
                    height: 1.1,
                  ),
                ),
              ),
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: dividerColor,
            ),
            // Next page button (Down arrow)
            Tooltip(
              message: 'الصفحة التالية',
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: canNext
                      ? () {
                          pdfState.flipPdfPageManual(next: true);
                        }
                      : null,
                  borderRadius:
                      const BorderRadius.vertical(bottom: Radius.circular(8)),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 28,
                      color: canNext ? primaryColor : disabledColor,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    } catch (_) {
      return const SizedBox.shrink();
    }
  }

  /// أزرار الإجراءات — يمين الشاشة (توقيع + إرجاع + حفظ)
  SingleChildScrollView _buildRightButtons() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CustomImageButton(
            key: tourService.saderDocSignatureButtonKey,
            onPressed: _currentDocLocked
                ? null
                : () {
                    if (_pdfTabKey.currentState == null) return;
                    setState(() {
                      _isSignatureMode = true;
                      _pdfTabKey.currentState!.isSignatureMode = true;
                      _isDrawingMode = false;
                      _pdfTabKey.currentState!.isDrawingMode = false;
                      _pdfTabKey.currentState!.finalizeCurrentStroke();
                      _pdfTabKey.currentState!.applyQuickSignature();
                    });
                    _handlePdfTabStateChange();
                  },
            onLongPress: _currentDocLocked
                ? null
                : () {
                    if (_pdfTabKey.currentState == null) return;
                    setState(() {
                      _isDrawingMode = false;
                      _pdfTabKey.currentState!.isDrawingMode = false;
                    });
                    _pdfTabKey.currentState!.showSignatureDialog();
                    _handlePdfTabStateChange();
                  },
            imagePath: 'assets/buttons/signature.png',
            imageSize: 18,
            imageColor: _currentDocLocked ? Colors.grey : Colors.green,
            borderColor:
                _currentDocLocked ? Colors.grey.shade300 : Colors.green,
            tooltipMessage: _hasSignature
                ? 'تعديل التوقيع'
                : 'التوقيع السريع — اضغط مطولاً للتصديق',
          ),
          const SizedBox(height: 10),
          CustomImageButton(
            key: tourService.saderDocReturnButtonKey,
            onPressed: !_canReturnToSpecialist
                ? null
                : () async {
                    if (_pdfTabKey.currentState == null) return;
                    final result =
                        await _pdfTabKey.currentState!.showConfirmationDialog();
                    if (result != 'return_specialist') return;
                    // returnToSpecialist → onDocumentStatusChanged → التنقل مرة واحدة
                    await _pdfTabKey.currentState!.returnToSpecialist();
                    if (!mounted) return;
                    _handlePdfTabStateChange();
                  },
            imagePath: 'assets/buttons/erga3.png',
            imageSize: 18,
            imageColor: !_canReturnToSpecialist ? Colors.grey : null,
            borderColor:
                !_canReturnToSpecialist ? Colors.grey.shade300 : Colors.grey,
            tooltipMessage: 'عودة المكاتبة الى المختص',
          ),
          const SizedBox(height: 10),
          CustomImageButton(
            key: tourService.saderDocSaveButtonKey,
            onPressed: _currentDocLocked || !_hasUnsavedChanges
                ? null
                : () async {
                    if (_pdfTabKey.currentState == null) return;
                    final pdfState = _pdfTabKey.currentState!;
                    // التنقل صريح من الزر — زي الوارد — مش بس من الـ callback
                    final saved = await pdfState.savePdfWithSignature(
                      notifyStatusChange: false,
                    );
                    if (!mounted) return;
                    _handlePdfTabStateChange();
                    if (!saved) return;
                    await _navigateToNextDocument(announceSaveSuccess: true);
                  },
            imagePath: 'assets/buttons/save.png',
            icon: Icons.save_sharp,
            imageSize: 30,
            iconColor: _hasUnsavedChanges && !_currentDocLocked
                ? Colors.blue
                : Colors.grey,
            imageColor:
                _hasUnsavedChanges && !_currentDocLocked ? null : Colors.grey,
            borderColor: _hasUnsavedChanges && !_currentDocLocked
                ? Colors.blue
                : Colors.grey,
            tooltipMessage:
                _hasUnsavedChanges ? 'حفظ' : 'لا توجد تعديلات للحفظ',
          ),
        ],
      ),
    );
  }
}

class SignaturePainterSader extends CustomPainter {
  final List<DrawnLineSader> lines;
  final List<Offset> currentLine;
  final Color currentLineColor;
  final double currentLineStrokeWidth;
  final double scrollOffset;
  final bool currentLineUsesViewportCoords;

  SignaturePainterSader({
    required this.lines,
    required this.currentLine,
    required this.currentLineColor,
    required this.currentLineStrokeWidth,
    this.scrollOffset = 0.0,
    this.currentLineUsesViewportCoords = false,
  });

  void _drawLineSegments(Canvas canvas, List<Offset> points, Paint paint) {
    StrokeRendering.drawSmoothStroke(canvas, points, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final savedLinePaint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    canvas.save();
    canvas.translate(0, -scrollOffset);
    for (var line in lines) {
      final marker = line.color.a < 1.0;
      savedLinePaint
        ..color = line.color
        ..strokeWidth = line.strokeWidth
        ..strokeCap = marker ? StrokeCap.square : StrokeCap.round;
      _drawLineSegments(canvas, line.points, savedLinePaint);
    }
    canvas.restore();

    if (currentLine.isNotEmpty) {
      final marker = currentLineColor.a < 1.0;
      final currentPaint = Paint()
        ..color = currentLineColor
        ..strokeWidth = currentLineStrokeWidth
        ..strokeCap = marker ? StrokeCap.square : StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true;

      if (currentLineUsesViewportCoords) {
        _drawLineSegments(canvas, currentLine, currentPaint);
      } else {
        canvas.save();
        canvas.translate(0, -scrollOffset);
        _drawLineSegments(canvas, currentLine, currentPaint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant SignaturePainterSader oldDelegate) {
    return oldDelegate.scrollOffset != scrollOffset ||
        oldDelegate.currentLineColor != currentLineColor ||
        oldDelegate.currentLineStrokeWidth != currentLineStrokeWidth ||
        oldDelegate.currentLineUsesViewportCoords !=
            currentLineUsesViewportCoords ||
        oldDelegate.currentLine != currentLine ||
        oldDelegate.lines.length != lines.length ||
        !_sameLines(oldDelegate.lines, lines);
  }

  bool _sameLines(List<DrawnLineSader> a, List<DrawnLineSader> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].color != b[i].color ||
          a[i].strokeWidth != b[i].strokeWidth ||
          a[i].points.length != b[i].points.length) {
        return false;
      }
    }
    return true;
  }
}
