// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/model/document_model.dart';
import 'package:newmsdcarcheive/view/screen/document_fullscreen_work_page_wared.dart';
import 'package:newmsdcarcheive/view/screen/document_details_page_wared.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/custom_image_button.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/manual_signature_confirm_dialog.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/missing_distribution_dialog.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/stroke_rendering.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/wared/pdf_tab_combined_wared.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/view/widgets/voice_to_text_button.dart';
import 'package:newmsdcarcheive/core/voice/voice_transcription_service.dart';
import 'package:newmsdcarcheive/core/services/workflow_tour_service.dart';
import 'package:newmsdcarcheive/core/database/wared_inbox_scope.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/tabadol_share_helper.dart';

class DocumentWared extends StatefulWidget {
  const DocumentWared({
    super.key,
    required this.controller,
    this.onReopenForEdit,
  });

  final DocumentDetailsControllerWared controller;
  final VoidCallback? onReopenForEdit;

  @override
  State<DocumentWared> createState() => _DocumentWaredState();
}

class _DocumentWaredState extends State<DocumentWared> {
  WorkflowTourService get tourService => Get.isRegistered<WorkflowTourService>()
      ? Get.find<WorkflowTourService>()
      : Get.put(WorkflowTourService());

  // Reference to the PdfTabCombined state to access its methods
  final GlobalKey<PdfTabCombinedState> _pdfTabKey =
      GlobalKey<PdfTabCombinedState>();

  // Drawing mode state
  bool _isDrawingMode = false;
  bool _isMarkerMode = false;
  bool _isSignatureMode = false;
  bool _isEraserMode = false;
  bool _hasDrawing = false;
  bool _hasSignature = false;
  bool _hasUnsavedChanges = false;
  bool _hasText = false;
  bool _hasTasherat = false;
  bool _hasVoiceNote = false;
  bool _isTextEditingMode = false;
  bool _isTasheratEditingMode = false;
  bool _isSignatureEditingMode = false;

  /// هل يمكن التراجع عن آخر خط بالقلم؟
  bool get _canUndoPenLine {
    final pdfState = _pdfTabKey.currentState;
    if (pdfState == null) return false;
    try {
      final page = pdfState.pdfViewerController.pageNumber;
      return pdfState.signatureLines.any((l) => l.pageNumber == page);
    } catch (_) {
      return pdfState.signatureLines.isNotEmpty;
    }
  }

  // Method to handle state changes from PdfTabCombined
  void _handlePdfTabStateChange() {
    setState(() {
      // Sync the local state with the PdfTabCombined state
      if (_pdfTabKey.currentState != null) {
        _isDrawingMode = _pdfTabKey.currentState!.isDrawingMode;
        _isMarkerMode = _pdfTabKey.currentState!.isMarkerMode;
        _isSignatureMode = _pdfTabKey.currentState!.isSignatureMode;
        _isEraserMode = _pdfTabKey.currentState!.isEraserMode;
        _hasDrawing = _pdfTabKey.currentState!.hasPendingDrawings() ||
            _pdfTabKey.currentState!.signatureLines.isNotEmpty;
        _hasSignature = _pdfTabKey.currentState!.hasVisibleSignature;
        _hasText = _pdfTabKey.currentState!.hasVisibleDistributionText;
        _hasTasherat = _pdfTabKey.currentState!.hasVisibleTasherat ||
            _pdfTabKey.currentState!.hasChosenTasherat;
        _hasVoiceNote = _pdfTabKey.currentState!.hasVisibleVoiceNote;
        _hasUnsavedChanges = _pdfTabKey.currentState!.hasUnsavedChanges();
        _isTextEditingMode = _pdfTabKey.currentState!.isTextEditingMode;
        _isTasheratEditingMode = _pdfTabKey.currentState!.isTasheratEditingMode;
        _isSignatureEditingMode =
            _pdfTabKey.currentState!.isSignatureEditingMode;

        // Only reset button states when control panel is hidden AND no modes are active
        // This prevents overriding the drawing mode state when it's intentionally turned off
        if (!_pdfTabKey.currentState!.isDrawingMode &&
            !_pdfTabKey.currentState!.isSignatureMode) {
          _isDrawingMode = false;
          _isMarkerMode = false;
          _isSignatureMode = false;
          _isEraserMode = false;
          // Only reset _hasDrawing if there are no current lines and no pending drawings
          if (!_pdfTabKey.currentState!.signatureLines.isNotEmpty &&
              !_pdfTabKey.currentState!.hasPendingDrawings()) {
            _hasDrawing = false;
          }
          // Don't reset tasherat, text, and signature states here - they should persist
          // _hasSignature = false;
          // _hasText = false;
          // _hasTasherat = false;
        }
      }
    });
  }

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

    final result = await Navigator.of(context).push<DocumentModel?>(
      MaterialPageRoute(
        builder: (_) => DocumentFullscreenWorkPageWared(
          controller: widget.controller,
        ),
      ),
    );

    if (!mounted) return;

    // بعد إرسال كل المكاتبات: ارجع لصندوق الوارد بدل شاشة تفاصيل فاضية
    if (widget.controller.documents.isEmpty) {
      Navigator.of(context).pop();
      return;
    }

    try {
      await widget.controller.loadAttachments();
      await _pdfTabKey.currentState?.reloadPdfFromDisk();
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
      final source = widget.controller.inboxSource;
      final nextDoc = result!;

      Navigator.of(context).pop();
      Get.delete<DocumentDetailsControllerWared>(tag: startTag);

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => DocumentDetailsPageWared(
            document: nextDoc,
            documentList: docList,
            source: source,
          ),
        ),
      );
    }
  }

  Widget _buildPdfTab() {
    return PdfTabCombinedWared(
      key: _pdfTabKey,
      controller: widget.controller,
      onStateChanged: _handlePdfTabStateChange,
      onOpenFullscreen:
          widget.controller.isReadOnly ? _openFullscreenReader : null,
    );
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
                            Expanded(
                              child: SizedBox(
                                height: Get.height,
                                child: _buildPdfTab(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _buildArchiveLeftTools(isDark),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Buttons(),
                            SizedBox(
                              height: Get.height,
                              width: Get.width * 0.76,
                              child: _buildPdfTab(),
                            ),
                            penButtons(),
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

  void _prepareForDrawingTool() {
    final pdfState = _pdfTabKey.currentState;
    if (pdfState == null) return;
    if (pdfState.selectedTasheratText != null) {
      pdfState.saveTasheratTemporarily();
    }
    if (pdfState.selectedBranchesText != null) {
      pdfState.saveTextTemporarily();
    }
    if (pdfState.signatureImage != null) {
      pdfState.saveSignatureTemporarily();
    }
  }

  void _togglePenDrawingMode() {
    if (widget.controller.isRegularOfficer) return;
    if (_pdfTabKey.currentState == null) return;
    final pdfState = _pdfTabKey.currentState!;
    _prepareForDrawingTool();
    pdfState.toggleDrawingMode();

    setState(() {
      _isDrawingMode = pdfState.isDrawingMode;
      _isMarkerMode = pdfState.isMarkerMode;
      _isSignatureMode = false;
      _isEraserMode = false;
      pdfState.isEraserMode = false;
      pdfState.selectedTasheratText = null;
    });

    _handlePdfTabStateChange();
  }

  void _toggleMarkerDrawingMode() {
    if (widget.controller.isRegularOfficer) return;
    if (_pdfTabKey.currentState == null) return;
    final pdfState = _pdfTabKey.currentState!;
    _prepareForDrawingTool();
    pdfState.toggleMarkerMode();

    setState(() {
      _isDrawingMode = pdfState.isDrawingMode;
      _isMarkerMode = pdfState.isMarkerMode;
      _isSignatureMode = false;
      _isEraserMode = false;
      pdfState.isEraserMode = false;
      pdfState.selectedTasheratText = null;
    });

    _handlePdfTabStateChange();
  }

  bool get _penToolActive => _isDrawingMode && !_isMarkerMode;
  bool get _markerToolActive => _isDrawingMode && _isMarkerMode;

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

  SingleChildScrollView penButtons() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disabledTint = isDark ? Colors.white38 : Colors.grey.shade400;
    final idleTint = isDark ? Colors.white54 : Colors.grey;
    final penEnabled = widget.controller.mainDocument.isNotEmpty;
    final source = widget.controller.inboxSource;
    final showTabadolShare = _showTabadolShare &&
        (source == WaredInboxSource.recent ||
            source.isNoBriefingInbox ||
            source.isDirectionBranch);

    return SingleChildScrollView(
      child: KeyedSubtree(
        key: tourService.docPenToolbarKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (showTabadolShare) ...[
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
            // CustomImageButton(
            //   onPressed: (widget.controller.mainDocument.isNotEmpty &&
            //           widget.controller.mainDocument.first["file_type"] == "2")
            //       ? () {
            //           showDialog(
            //             context: context,
            //             builder: (BuildContext context) {
            //               return AlertDialog(
            //                 title: const Text(
            //                   'تأكيد إعادة التحميل',
            //                   style: TextStyle(
            //                     fontFamily: 'Cairo',
            //                     fontWeight: FontWeight.bold,
            //                   ),
            //                 ),
            //                 content: const Text(
            //                   'هل أنت متأكد من إعادة تحميل الملف الأصلي؟ سيتم حذف جميع التغييرات.',
            //                   style: TextStyle(
            //                     fontFamily: 'Cairo',
            //                   ),
            //                 ),
            //                 actions: [
            //                   TextButton(
            //                     onPressed: () {
            //                       Navigator.of(context).pop();
            //                     },
            //                     child: const Text(
            //                       'إلغاء',
            //                       style: TextStyle(
            //                         fontFamily: 'Cairo',
            //                       ),
            //                     ),
            //                   ),
            //                   TextButton(
            //                     onPressed: () {
            //                       Navigator.of(context).pop();
            //                       if (_pdfTabKey.currentState != null) {
            //                         _pdfTabKey.currentState!.resetToOriginal();
            //                         setState(() {
            //                           _isDrawingMode = false;
            //                           _isSignatureMode = false;
            //                           _isEraserMode = false;
            //                         });
            //                         _handlePdfTabStateChange();
            //                       }
            //                     },
            //                     child: const Text(
            //                       'تأكيد',
            //                       style: TextStyle(
            //                         fontFamily: 'Cairo',
            //                         color: Colors.red,
            //                       ),
            //                     ),
            //                   ),
            //                 ],
            //               );
            //             },
            //           );
            //         }
            //       : null,
            //   isEnabled: widget.controller.mainDocument.isNotEmpty &&
            //       widget.controller.mainDocument.first["file_type"] == "2",
            //   icon: Icons.refresh,
            //   iconColor: (widget.controller.mainDocument.isNotEmpty &&
            //           widget.controller.mainDocument.first["file_type"] == "2")
            //       ? Colors.red
            //       : Colors.grey,
            //   imagePath: 'assets/buttons/reset.png',
            //   imageSize: 30,
            //   imageColor: (widget.controller.mainDocument.isNotEmpty &&
            //           widget.controller.mainDocument.first["file_type"] == "2")
            //       ? null
            //       : Colors.grey,
            //   borderColor: (widget.controller.mainDocument.isNotEmpty &&
            //           widget.controller.mainDocument.first["file_type"] == "2")
            //       ? Colors.grey
            //       : Colors.grey,
            //   tooltipMessage: "إعادة تحميل الملف الأصلي",
            // ),
            // const SizedBox(height: 6),
            if (widget.controller.isLeadership) ...[
              CustomImageButton(
                onPressed: penEnabled ? _togglePenDrawingMode : null,
                imagePath: 'assets/buttons/pen.png',
                imageSize: 30,
                borderColor: _penToolActive
                    ? Colors.blue
                    : (penEnabled ? idleTint : disabledTint),
                imageColor: _penToolActive
                    ? Colors.blue
                    : (penEnabled
                        ? (isDark ? Colors.white : null)
                        : disabledTint),
                tooltipMessage: _penToolActive
                    ? 'إيقاف القلم للتمرير'
                    : (_hasDrawing ? 'استكمال الكتابة بالقلم' : 'وضع القلم'),
              ),
              const SizedBox(height: 6),
              CustomImageButton(
                onPressed:
                    widget.controller.mainDocument.isNotEmpty && _canUndoPenLine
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
                  if (!penEnabled || widget.controller.isReadOnly) return;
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
                          : (_hasVoiceNote
                              ? AppColor.inkForManagerLevel(
                                  widget.controller.managerLevel.value)
                              : VoiceToTextButton.micColor),
                      borderColor: isOffline
                          ? Colors.grey.withOpacity(0.3)
                          : (_hasVoiceNote
                              ? AppColor.inkForManagerLevel(
                                  widget.controller.managerLevel.value)
                              : VoiceToTextButton.micColor),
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
                              onTap: () {
                                _pdfTabKey.currentState?.clearPlacedVoiceNote();
                                _handlePdfTabStateChange();
                              },
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.transparent,
                                  border:
                                      Border.all(width: 1, color: Colors.red),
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
                onPressed: penEnabled ? _toggleMarkerDrawingMode : null,
                imagePath: '',
                imageSize: 30,
                borderColor: _markerToolActive
                    ? Colors.blue
                    : (penEnabled ? idleTint : disabledTint),
                iconChild: Center(
                  child: FaIcon(
                    FontAwesomeIcons.highlighter,
                    size: 30,
                    color: _markerToolActive
                        ? Colors.blue
                        : (penEnabled
                            ? (isDark ? Colors.white : AppColor.primaryColor)
                            : disabledTint),
                  ),
                ),
                tooltipMessage:
                    _markerToolActive ? 'إيقاف الماركر للتمرير' : 'وضع الماركر',
              ),
            ],
            const SizedBox(height: 10),
            _buildPageNavigationControls(isDark),
          ],
        ),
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
          if (widget.onReopenForEdit != null) ...[
            CustomImageButton(
              onPressed: widget.onReopenForEdit,
              imagePath: '',
              icon: Icons.edit_note,
              iconSize: 32,
              iconColor: Colors.amber.shade800,
              borderColor: Colors.amber.shade800,
              tooltipMessage: 'تعديل المكاتبة',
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

  // Navigate to next document after saving
  void _navigateToNextDocument({
    bool announceSaveSuccess = false,
    bool announceSendToManagerSuccess = false,
  }) {
    void announce(String title, String message) {
      showStatusSnackbar(title, message, isSuccess: true);
    }

    void exitToInbox(DocumentModel currentDoc) {
      final scopedTag = DocumentDetailsPageWared.makeControllerTag(
        source: widget.controller.inboxSource,
        document: currentDoc,
      );
      final legacyTag = currentDoc.id?.toString() ?? currentDoc.documentId;
      widget.controller.removeFromCurrentNavigationList(currentDoc.documentId);
      if (!mounted) return;
      Navigator.of(context).pop();
      Get.delete<DocumentDetailsControllerWared>(tag: scopedTag, force: true);
      Get.delete<DocumentDetailsControllerWared>(tag: legacyTag, force: true);
    }

    final isAnySuccess = announceSaveSuccess || announceSendToManagerSuccess;

    // إرسال للمدير: ارجع للوارد فورًا — replace لصفحة تفاصيل تانية
    // بيكرّر GlobalKeys وبيودي الشاشة سودا.
    if (announceSendToManagerSuccess) {
      announce('تم الإرسال للمدير', 'تم إرسال المكاتبة للمدير بنجاح');
      if (widget.controller.documents.isEmpty) {
        if (mounted) Navigator.of(context).pop();
      } else {
        exitToInbox(
          widget.controller
              .documents[widget.controller.currentDocumentIndex.value],
        );
      }
      return;
    }

    if (widget.controller.documents.isEmpty) {
      if (announceSendToManagerSuccess) {
        announce('تم الإرسال للمدير', 'تم إرسال المكاتبة للمدير بنجاح');
      } else {
        announce(
          announceSaveSuccess ? 'تم الحفظ' : 'تنبيه',
          announceSaveSuccess
              ? saveSuccessMessage(isLastInList: true)
              : 'هذه آخر مكاتبة في القائمة',
        );
      }
      // بعد حفظ آخر مكاتبة القائمة فاضية — ارجع للوارد قبل ما المزامنة تبوّظ الشاشة
      if (isAnySuccess && mounted) {
        Navigator.of(context).pop();
      }
      return;
    }

    final currentDoc = widget
        .controller.documents[widget.controller.currentDocumentIndex.value];
    final currentId = currentDoc.documentId;
    final DocumentModel? nextDoc =
        widget.controller.goToNextDocument(currentDocumentId: currentId);

    if (nextDoc == null) {
      if (announceSendToManagerSuccess) {
        announce('تم الإرسال للمدير', 'تم إرسال آخر مكاتبة للمدير بنجاح');
      } else {
        announce(
          announceSaveSuccess ? 'تم الحفظ' : 'تنبيه',
          announceSaveSuccess
              ? saveSuccessMessage(isLastInList: true)
              : 'هذه آخر مكاتبة في القائمة',
        );
      }
      // آخر مكاتبة بعد الحفظ: اخرج للتفاصيل → الوارد
      if (isAnySuccess) {
        exitToInbox(currentDoc);
      }
      return;
    }

    // بعد الحفظ المحلي: شيل من قائمة الجلسة فقط — بدون syncedAway
    // حتى تظل قابلة للفتح من «ما تم توزيعه» / جميع المكاتبات.
    widget.controller.removeFromCurrentNavigationList(currentId);
    final docList = widget.controller.documents.toList();
    final source = widget.controller.inboxSource;
    final scopedTag = DocumentDetailsPageWared.makeControllerTag(
      source: widget.controller.inboxSource,
      document: currentDoc,
    );
    final legacyTag = currentDoc.id?.toString() ?? currentDoc.documentId;

    final nav = Navigator.of(context);
    nav.pushReplacement(
      MaterialPageRoute(
        builder: (context) => DocumentDetailsPageWared(
          document: nextDoc,
          documentList: docList,
          source: source,
        ),
      ),
    );
    Get.delete<DocumentDetailsControllerWared>(tag: scopedTag, force: true);
    Get.delete<DocumentDetailsControllerWared>(tag: legacyTag, force: true);

    if (announceSendToManagerSuccess) {
      announce('تم الإرسال للمدير', 'تم إرسال المكاتبة للمدير بنجاح');
    } else if (announceSaveSuccess) {
      announce('تم الحفظ', saveSuccessMessage());
    }
  }

  SingleChildScrollView Buttons() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SingleChildScrollView(
            child: Column(children: [
              if (widget.controller.isLeadership) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    CustomImageButton(
                      key: tourService.docTasheratButtonKey,
                      onLongPress: () {
                        // Long press - show temporary tasherat overlay
                        if (_pdfTabKey.currentState != null) {
                          _pdfTabKey.currentState!
                              .showTemporaryOverlay('tasherat');
                        }
                      },
                      onLongPressEnd: (details) {
                        // End long press - hide temporary tasherat overlay
                        if (_pdfTabKey.currentState != null) {
                          _pdfTabKey.currentState!.hideTemporaryOverlay();
                        }
                      },
                      onPressed: () {
                        // Tasherat functionality - Toggle tasherat mode
                        if (_pdfTabKey.currentState != null) {
                          // Disable other modes first and auto-save all other annotations
                          if (_pdfTabKey.currentState!.selectedBranchesText !=
                              null) {
                            _pdfTabKey.currentState!.saveTextTemporarily();
                          }
                          if (_pdfTabKey.currentState!.signatureImage != null) {
                            _pdfTabKey.currentState!.saveSignatureTemporarily();
                          }
                          if (_pdfTabKey
                              .currentState!.signatureLines.isNotEmpty) {
                            _pdfTabKey.currentState!
                                .saveDrawingLinesTemporarily();
                          }
                          setState(() {
                            _isDrawingMode = false;
                            _pdfTabKey.currentState!.isDrawingMode = false;
                            _isSignatureMode = false;
                            _pdfTabKey.currentState!.isSignatureMode = false;
                          });

                          if (_pdfTabKey
                              .currentState!.signatureLines.isNotEmpty) {
                            _pdfTabKey.currentState!
                                .saveDrawingLinesTemporarily();
                          }

                          if (_pdfTabKey.currentState!.selectedTasheratText ==
                              null) {
                            _pdfTabKey.currentState!.showTasheratDialog();
                          } else {
                            _pdfTabKey.currentState!.showTasheratDialog();
                          }

                          setState(() {
                            _isDrawingMode =
                                _pdfTabKey.currentState!.isDrawingMode;
                            _isSignatureMode =
                                _pdfTabKey.currentState!.isSignatureMode;
                          });
                        }
                      },
                      icon: Icons.note_alt,
                      imageColor: AppColor.primaryColor,
                      imagePath: 'assets/icons/comment.png',
                      imageSize: 30,
                      borderColor: _hasTasherat
                          ? AppColor.inkForManagerLevel(
                              widget.controller.managerLevel.value)
                          : Colors.grey,
                      tooltipMessage: _hasTasherat
                          ? (_pdfTabKey.currentState?.hasVisibleTasherat == true
                              ? (_isTasheratEditingMode
                                  ? "تثبيت التأشيرات"
                                  : "تحرير التأشيرات")
                              : "التأشيرات (محفوظة في النظام)")
                          : "التأشيرات",
                    ),
                    const SizedBox(width: 5),
                    ((_pdfTabKey.currentState?.hasVisibleTasherat == true)
                        ? Tooltip(
                            message: "مسح التأشيرة من الورقة",
                            child: GestureDetector(
                              onTap: () {
                                _pdfTabKey.currentState!.clearPlacedTasherat();
                                _handlePdfTabStateChange();
                              },
                              child: Container(
                                decoration: BoxDecoration(
                                  border:
                                      Border.all(width: 1, color: Colors.red),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Icon(
                                  Icons.remove,
                                  size: 30,
                                  color: Colors.red,
                                ),
                              ),
                            ))
                        : const SizedBox(width: 32)),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  CustomImageButton(
                    key: tourService.docDistributionButtonKey,
                    onLongPress: () {
                      if (_pdfTabKey.currentState != null) {
                        _pdfTabKey.currentState!.showTemporaryOverlay('text');
                      }
                    },
                    onLongPressEnd: (details) {
                      if (_pdfTabKey.currentState != null) {
                        _pdfTabKey.currentState!.hideTemporaryOverlay();
                      }
                    },
                    onPressed: () {
                      if (_pdfTabKey.currentState != null) {
                        if (_pdfTabKey.currentState!.selectedTasheratText !=
                            null) {
                          _pdfTabKey.currentState!.saveTasheratTemporarily();
                        }
                        if (_pdfTabKey.currentState!.signatureImage != null) {
                          _pdfTabKey.currentState!.saveSignatureTemporarily();
                        }
                        if (_pdfTabKey
                            .currentState!.signatureLines.isNotEmpty) {
                          _pdfTabKey.currentState!
                              .saveDrawingLinesTemporarily();
                        }
                        setState(() {
                          _isDrawingMode = false;
                          _pdfTabKey.currentState!.isDrawingMode = false;
                          _isSignatureMode = false;
                          _pdfTabKey.currentState!.isSignatureMode = false;
                        });

                        if (_pdfTabKey
                            .currentState!.signatureLines.isNotEmpty) {
                          _pdfTabKey.currentState!
                              .saveDrawingLinesTemporarily();
                        }

                        if (_pdfTabKey.currentState!.selectedBranchesText ==
                            null) {
                          _pdfTabKey.currentState!.showDistributionDialog();
                        } else {
                          _pdfTabKey.currentState!.showDistributionDialog();
                        }

                        setState(() {
                          _isDrawingMode =
                              _pdfTabKey.currentState!.isDrawingMode;
                          _isSignatureMode =
                              _pdfTabKey.currentState!.isSignatureMode;
                        });

                        _handlePdfTabStateChange();
                      }
                    },
                    icon: Icons.account_tree,
                    imageColor: AppColor.primaryColor,
                    imagePath: 'assets/icons/branch_icon_blue.png',
                    imageSize: 30,
                    borderColor: (_hasText ||
                            (widget.controller.isRegularOfficer &&
                                (widget.controller.selectedBranches
                                        .isNotEmpty ||
                                    widget.controller.selectedOfficers
                                        .isNotEmpty)))
                        ? (widget.controller.isRegularOfficer
                            ? AppColor.primaryColor
                            : AppColor.inkForManagerLevel(
                                widget.controller.managerLevel.value))
                        : Colors.grey,
                    tooltipMessage: _hasText ||
                            (widget.controller.isRegularOfficer &&
                                (widget.controller.selectedBranches
                                        .isNotEmpty ||
                                    widget.controller.selectedOfficers
                                        .isNotEmpty))
                        ? "التوزيع"
                        : 'التوزيع',
                  ),
                  const SizedBox(width: 5),
                  (_hasText
                      ? Tooltip(
                          message: "مسح النص",
                          child: GestureDetector(
                            onTap: () {
                              _pdfTabKey.currentState!.clearPlacedText();
                              _handlePdfTabStateChange();
                            },
                            child: Container(
                              decoration: BoxDecoration(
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
                        )
                      : const SizedBox(width: 32)),
                ],
              ),
              const SizedBox(height: 10),
              if (widget.controller.isLeadership) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    CustomImageButton(
                      key: tourService.docSignatureButtonKey,
                      onLongPress: () {
                        _pdfTabKey.currentState!.showSignatureDialog();
                      },
                      onLongPressEnd: (details) {
                        if (_pdfTabKey.currentState != null) {
                          _pdfTabKey.currentState!.hideTemporaryOverlay();
                        }
                      },
                      onPressed: () {
                        if (_pdfTabKey.currentState != null) {
                          setState(() {
                            _isSignatureMode = true;
                            _pdfTabKey.currentState!.isSignatureMode = true;

                            _isDrawingMode = false;
                            _pdfTabKey.currentState!.isDrawingMode = false;
                            _pdfTabKey.currentState!.finalizeCurrentStroke();

                            _pdfTabKey.currentState!.applyQuickSignature();
                          });
                          _handlePdfTabStateChange();
                        }
                      },
                      imagePath: 'assets/buttons/signature.png',
                      imageSize: 30,
                      imageColor: AppColor.inkForManagerLevel(
                          widget.controller.managerLevel.value),
                      borderColor: _hasSignature
                          ? AppColor.inkForManagerLevel(
                              widget.controller.managerLevel.value)
                          : Colors.grey,
                      tooltipMessage: _hasSignature
                          ? "إخفاء التوقيع السريع (محفوظ مؤقتاً)"
                          : "التوقيع السريع",
                    ),
                    if (_hasSignature) const SizedBox(width: 5),
                    _hasSignature
                        ? Tooltip(
                            message: "مسح التوقيع",
                            child: GestureDetector(
                              onTap: () {
                                _pdfTabKey.currentState!.clearPlacedSignature();
                                _handlePdfTabStateChange();
                              },
                              child: Container(
                                decoration: BoxDecoration(
                                  border:
                                      Border.all(width: 1, color: Colors.red),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Icon(
                                  Icons.remove,
                                  size: 30,
                                  color: Colors.red,
                                ),
                              ),
                            ),
                          )
                        : const SizedBox(width: 37),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              if (widget.controller.isDeputyLevel &&
                  widget.controller.inboxSource == WaredInboxSource.recent) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    CustomImageButton(
                      key: tourService.docSendToManagerButtonKey,
                      onPressed: () async {
                        final pdfState = _pdfTabKey.currentState;
                        if (pdfState == null) return;

                        if (!await _ensureHasDistributions(context, pdfState)) {
                          return;
                        }

                        if (!context.mounted) return;
                        final confirm =
                            await _showSendToManagerConfirmDialog(context);
                        if (confirm != true) return;
                        if (!context.mounted) return;

                        final saved = await pdfState.saveFromRightToolbar(
                          () => showManualSignatureConfirmDialog(context),
                          isSendToManager: true,
                        );
                        if (saved) {
                          widget.controller.hasSavedReopenedDocument = true;
                          _handlePdfTabStateChange();
                          _navigateToNextDocument(
                            announceSendToManagerSuccess: true,
                          );
                        }
                      },
                      imagePath: '',
                      icon: Icons.fact_check_rounded,
                      imageSize: 30,
                      iconSize: 30,
                      iconColor: AppColor.secondaryColor,
                      borderColor: AppColor.secondaryColor,
                      tooltipMessage: 'إرسال للمدير',
                    ),
                    const SizedBox(width: 37),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  CustomImageButton(
                    key: tourService.docSaveButtonKey,
                    onPressed: () async {
                      final pdfState = _pdfTabKey.currentState;
                      if (pdfState == null) return;

                      if (!await _ensureHasDistributions(context, pdfState)) {
                        return;
                      }

                      final saved = await pdfState.saveFromRightToolbar(
                        () => showManualSignatureConfirmDialog(context),
                      );
                      if (saved) {
                        widget.controller.hasSavedReopenedDocument = true;
                        _handlePdfTabStateChange();
                        _navigateToNextDocument(announceSaveSuccess: true);
                      }
                    },
                    imagePath: 'assets/buttons/save.png',
                    icon: Icons.save_sharp,
                    imageSize: 30,
                    iconColor: Colors.blue,
                    borderColor: Colors.blue,
                    tooltipMessage:
                        _hasUnsavedChanges ? 'حفظ الكل' : 'حفظ وإرسال',
                  ),
                  const SizedBox(width: 37),
                ],
              )
            ]),
          ),
        ],
      ),
    );
  }

  /// التحقق من وجود أفرع للتوزيع قبل الحفظ أو الإرسال
  Future<bool> _ensureHasDistributions(
    BuildContext context,
    PdfTabCombinedState pdfState,
  ) async {
    // فحص التحديدات بالذاكرة وقاعدة البيانات (باستثناء فرع القائد/المستخدم نفسه)
    final hasDist =
        await widget.controller.hasDistributionsForCurrentDocument();
    if (hasDist) {
      return true;
    }

    // لم يتم تحديد أي أفرع للتوزيع -> إظهار نافذة التنبيه ومنع الحفظ/الخروج
    if (!context.mounted) return false;
    final openPicker = await showMissingDistributionDialog(context);
    if (openPicker == true && mounted) {
      pdfState.showDistributionDialog();
    }
    return false;
  }

  /// حوار تأكيد إرسال المكاتبة للمدير كمقترح من النائب
  Future<bool?> _showSendToManagerConfirmDialog(BuildContext context) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (dialogContext) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: AppColor.secondaryColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.fact_check_rounded,
                      color: AppColor.secondaryColor,
                      size: 38,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'إرسال للمدير',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.bold,
                      fontSize: 22,
                      color: AppColor.primaryColor,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: AppColor.forthColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColor.primaryColor.withValues(alpha: 0.12),
                      ),
                    ),
                    child: const Text(
                      'هل تريد إرسال المكاتبة ومقترح التوزيعات إلى السيد المدير؟',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        height: 1.5,
                        color: AppColor.textColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColor.errorColor,
                            side: const BorderSide(color: AppColor.errorColor),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(false),
                          child: const Text(
                            'إلغاء',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColor.secondaryColor,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(true),
                          child: const Text(
                            'إرسال',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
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

class SignaturePainterWared extends CustomPainter {
  final List<DrawnLineWared> lines;
  final List<Offset> currentLine;
  final Color currentLineColor;
  final double currentLineStrokeWidth;
  final double scrollOffset;
  final bool currentLineUsesViewportCoords;

  SignaturePainterWared({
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
  bool shouldRepaint(covariant SignaturePainterWared oldDelegate) {
    return oldDelegate.scrollOffset != scrollOffset ||
        oldDelegate.currentLineColor != currentLineColor ||
        oldDelegate.currentLineStrokeWidth != currentLineStrokeWidth ||
        oldDelegate.currentLineUsesViewportCoords !=
            currentLineUsesViewportCoords ||
        oldDelegate.currentLine != currentLine ||
        oldDelegate.lines.length != lines.length;
  }
}
