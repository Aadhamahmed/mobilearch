import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/wared/attachment_wared.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/distribution_content.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/distribution_tap.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/wared/distribution_path_wared.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/wared/document_wared.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/wared/document_info_tab_wared.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/wared/reffered_wared.dart';
import 'package:newmsdcarcheive/model/document_model.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/documents_details_tabs.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/nav_doc_button.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/wared/tashera_page.dart';
import '../../controller/document_details_controller_wared.dart';
import '../../core/constant/color.dart';
import '../../core/database/wared_inbox_scope.dart';
import '../../core/services/workflow_tour_service.dart';
import '../../core/services/services.dart';
import '../../core/functions/check_internet.dart';
import '../../core/sync/document_inbox_purge.dart';

class DocumentDetailsPageWared extends StatefulWidget {
  final DocumentModel document;
  final List<DocumentModel> documentList;
  final WaredInboxSource source;
  final bool isReopenedForEdit;

  const DocumentDetailsPageWared({
    super.key,
    required this.document,
    required this.documentList,
    this.source = WaredInboxSource.recent,
    this.isReopenedForEdit = false,
  });

  static String makeControllerTag({
    required WaredInboxSource source,
    required DocumentModel document,
  }) {
    final docKey = document.id?.toString() ?? document.documentId;
    return '${source.name}_$docKey';
  }

  @override
  State<DocumentDetailsPageWared> createState() =>
      _DocumentDetailsPageWaredState();
}

class _DocumentDetailsPageWaredState extends State<DocumentDetailsPageWared> {
  WorkflowTourService get tourService => Get.isRegistered<WorkflowTourService>()
      ? Get.find<WorkflowTourService>()
      : Get.put(WorkflowTourService());

  late final DocumentDetailsControllerWared controller;
  bool isSelected = true;
  bool officerDistributionTable = true;
  bool _userSwitchedDistributionTab = false;
  final TextEditingController _searchController = TextEditingController();

  String get _controllerTag => DocumentDetailsPageWared.makeControllerTag(
        source: widget.source,
        document: widget.document,
      );

  bool get isArchive => widget.source == WaredInboxSource.archive;
  bool get _isRecentLike =>
      widget.source == WaredInboxSource.recent ||
      widget.source == WaredInboxSource.directionBranch;

  Future<void> _handleBack() async {
    if (widget.isReopenedForEdit && !controller.hasSavedReopenedDocument) {
      await controller.cancelReopenedEdit(widget.document.documentId);
    } else {
      try {
        await controller.refreshSourceInbox();
      } catch (e) {}
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void initState() {
    super.initState();
    DocumentInboxPurge.markActive(widget.document.documentId);
    tourService.resetDocDetailsKeys();
    // إنشاء وحدة تحكم جديدة في كل مرة
    controller =
        Get.put(DocumentDetailsControllerWared(), tag: _controllerTag);
    controller.isReopenedForEdit = widget.isReopenedForEdit;
    controller.setInboxScope(WaredInboxScope.fromSource(widget.source));
    unawaited(controller.updateRelatedCount(widget.document.documentId));

    // تهيئة البيانات لضمان حالة جديدة
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      controller.setInboxScope(WaredInboxScope.fromSource(widget.source));
      controller.setDocumentList(
        widget.documentList,
        widget.document,
      );
      await controller.getManagerLevel();
      if (mounted && !_userSwitchedDistributionTab) {
        final defaultToBranches = !controller.isRegularOfficer;
        if (isSelected != defaultToBranches ||
            officerDistributionTable != defaultToBranches) {
          setState(() {
            isSelected = defaultToBranches;
            officerDistributionTable = defaultToBranches;
          });
        }
      }
      controller.unzipDocument(widget.document);
      await controller.loadAttachments();
      await controller.loadRelatedDocuments();

      // Load document-specific distributions instead of all officers and branches
      controller.loadDocumentDistributions();
      controller.getTasheratName();

      if (mounted && widget.source == WaredInboxSource.recent) {
        _checkAndTriggerDocDetailsTour();
      }
    });
  }

  void _checkAndTriggerDocDetailsTour() {
    final prefs = Get.isRegistered<MyServices>()
        ? Get.find<MyServices>().sharedPreferences
        : null;
    final seenMain =
        prefs != null && tourService.hasSeenDocDetailsTour(prefs);
    final showSendOnly = controller.isDeputyLevel &&
        prefs != null &&
        !tourService.hasSeenSendToManagerTour(prefs);
    if (seenMain && !showSendOnly) return;

    void tryShowTour() {
      if (!mounted) return;
      Future.delayed(const Duration(milliseconds: 750), () {
        if (!mounted) return;
        if (!seenMain) {
          tourService.showDocumentDetailsTour(context, force: false);
        } else {
          tourService.showSendToManagerStep(context);
        }
      });
    }

    if (controller.isPdfLoading.value) {
      late final Worker worker;
      worker = ever(controller.isPdfLoading, (isLoading) {
        if (!isLoading && mounted) {
          worker.dispose();
          tryShowTour();
        }
      });
    } else {
      tryShowTour();
    }
  }

  @override
  void dispose() {
    DocumentInboxPurge.markInactive(widget.document.documentId);
    super.dispose();
  }

  RxString selectedFilePath = ''.obs;
  RxString selectedFileExtention = ''.obs;

  Future<void> _handleReopenDocumentForEdit(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (dialogCtx) {
        final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
        return Dialog(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: AppColor.primaryColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.edit_note_rounded,
                      color: AppColor.primaryColor,
                      size: 40,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'تعديل المكاتبة',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.bold,
                      fontSize: 22,
                      color: isDark ? Colors.white : AppColor.primaryColor,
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
                      color: isDark
                          ? const Color(0xFF0F172A)
                          : AppColor.forthColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: (isDark ? Colors.white24 : AppColor.primaryColor)
                            .withValues(alpha: 0.12),
                      ),
                    ),
                    child: Text(
                      'هل تريد تعديل الاجراءات المتخذة على المكاتبة؟',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        height: 1.6,
                        color: isDark ? Colors.white70 : AppColor.textColor,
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
                          onPressed: () => Navigator.of(dialogCtx).pop(false),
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
                            backgroundColor: AppColor.primaryColor,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                          onPressed: () => Navigator.of(dialogCtx).pop(true),
                          child: const Text(
                            'تعديل',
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

    if (confirmed != true || !mounted) return;

    Get.dialog(
      const Center(child: CircularProgressIndicator()),
      barrierDismissible: false,
    );

    try {
      final docId = widget.document.documentId;
      final restoredDoc = await controller.reopenArchiveDocumentForEdit(docId);

      if (Get.isDialogOpen == true) {
        Get.back();
      }

      if (restoredDoc == null) {
        showStatusSnackbar(
          'خطأ',
          'تعذّر استرجاع المكاتبة من الأرشيف',
          isSuccess: false,
        );
        return;
      }

      if (!mounted) return;

      final oldTag = _controllerTag;
      // استبدال شاشة تفاصيل الأرشيف مباشرة بشاشة الوارد حديثاً بكامل الصلاحيات
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (context) => DocumentDetailsPageWared(
            document: restoredDoc,
            documentList: [restoredDoc],
            source: WaredInboxSource.recent,
            isReopenedForEdit: true,
          ),
        ),
      );
      Get.delete<DocumentDetailsControllerWared>(tag: oldTag, force: true);
    } catch (e) {
      if (Get.isDialogOpen == true) {
        Get.back();
      }
      showStatusSnackbar(
        'خطأ',
        'حدث خطأ أثناء نقل المكاتبة: $e',
        isSuccess: false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Get.theme;
    final isDark = theme.brightness == Brightness.dark;
    final panelColor =
        isDark ? const Color(0xFF1E3A4A) : Colors.white;
    final panelBorder = isDark ? Colors.white24 : Colors.grey;
    final recentNavHeight =
        (MediaQuery.sizeOf(context).height * 0.02 + 22).clamp(40.0, 60.0);

    Widget buildPage(int tabCount) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTabController(
          key: ValueKey('tab-controller-$tabCount'),
          length: tabCount,
          child: PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) async {
              if (didPop) return;
              await _handleBack();
            },
            child: Scaffold(
          backgroundColor: theme.scaffoldBackgroundColor,
          appBar: AppBar(
            backgroundColor:
                isDark ? const Color(0xFF1E3A4A) : AppColor.forthColor,
            elevation: 0,
            title: Center(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Row(
                  //   mainAxisAlignment: MainAxisAlignment.center,
                  //   children: [
                  //     const FaIcon(
                  //       Icons.email,
                  //       color: AppColor.primaryColor,
                  //       size: 22,
                  //     ),
                  //     SizedBox(width: 12),
                  //     Text(
                  //       widget.document.documentNumber == "بدون"
                  //           ? "مكاتبة واردة بتاريخ ${widget.document.documentDate}"
                  //           : "مكاتبة واردة رقم ${widget.document.documentNumber} بتاريخ ${widget.document.documentDate}",
                  //       style:
                  //           theme.textTheme.titleMedium!.copyWith(fontSize: 20),
                  //     ),
                  //   ],
                  // ),
                  Obx(() {
                    final title = widget.document.documentTitle;
                    return Tooltip(
                      message: title,
                      waitDuration: const Duration(milliseconds: 300),
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                        textAlign: TextAlign.right,
                        style: theme.textTheme.titleMedium!.copyWith(
                            fontSize: 16,
                            color: () {
                              // النائب (level 2) يشوف مكاتبات المدير بأحمر
                              if (controller.managerLevel.value == "2" &&
                                  widget.document.fromManager == "1.0") {
                                return Colors.red;
                              }
                              // المدير (level 1) يشوف مكاتبات النائب بأخضر
                              if (controller.managerLevel.value == "1" &&
                                  widget.document.fromDeputy == "1.0") {
                                return Colors.green;
                              }
                              return isDark ? Colors.white : Colors.black;
                            }()),
                      ),
                    );
                  }),
                ],
              ),
            ),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(60),
              child: Obx(
                () => KeyedSubtree(
                  key: tourService.docTabsKey,
                  child: DocumentsDetailsTabs(
                    documentType: 'wared',
                    attachmentsCount: controller.relatedAttachments.length,
                    isArchive: isArchive,
                    showTasheratTab: controller.isLeadership,
                    showInfoDecisionIcon: _hasWaredDecisionOrOpinion(),
                    relatedCount: controller.relatedCount.value,
                    distributionStepsCount: controller.distributionSteps.length,
                  ),
                ),
              ),
            ),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              iconSize: 35,
              color: isDark ? Colors.white70 : Colors.grey[600],
              onPressed: () => _handleBack(),
              tooltip: 'رجوع',
            ),
            actions: [
              if (!widget.isReopenedForEdit) ...[
                KeyedSubtree(
                  key: tourService.docNavButtonsKey,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Obx(() {
                        final remaining =
                            DocumentDetailsControllerWared.uiRemainingDocuments.value;
                        if (remaining <= 0) {
                          return const SizedBox.shrink();
                        }
                        final isRecent = _isRecentLike;
                        final total =
                            DocumentDetailsControllerWared.uiTotalDocuments.value;
                        final label = Text(
                          isRecent ? 'المتبقي $remaining' : '$remaining',
                          style: TextStyle(
                            fontSize: 18,
                            color: isDark
                                ? AppColor.secondaryColor
                                : AppColor.primaryColor,
                            fontWeight: FontWeight.bold,
                          ),
                        );
                        return Container(
                          height: isRecent ? recentNavHeight : null,
                          alignment: Alignment.center,
                          margin: EdgeInsets.symmetric(
                            horizontal: MediaQuery.of(context).size.width * 0.01,
                          ),
                          constraints: isRecent
                              ? BoxConstraints.tightFor(height: recentNavHeight)
                              : const BoxConstraints(
                                  minWidth: 60,
                                  maxWidth: 120,
                                  minHeight: 40,
                                  maxHeight: 60,
                                ),
                          padding: EdgeInsets.symmetric(
                            horizontal: isRecent ? 6 : 4,
                            vertical: isRecent
                                ? 0
                                : MediaQuery.of(context).size.height * 0.01,
                          ),
                          decoration: BoxDecoration(
                            color: const Color.fromARGB(255, 73, 142, 188)
                                .withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: AppColor.primaryColor.withOpacity(0.3)),
                          ),
                          child: isRecent
                              ? label
                              : FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      label,
                                      const SizedBox(width: 6),
                                      Text(
                                        'من $total',
                                        style: TextStyle(
                                          fontSize: 18,
                                          color: isDark
                                              ? Colors.white70
                                              : Colors.grey[600],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                        );
                      }),
                      const SizedBox(width: 8),
                      Obx(() => Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              NavDocButton(
                                icon: Icons.arrow_back_ios_new_rounded,
                                label: 'السابق',
                                tooltip: 'المكاتبة السابقة',
                                disabled: controller.backIsDisabled,
                                isTrailing: false,
                                height: _isRecentLike
                                    ? recentNavHeight
                                    : null,
                                onTap: () async {
                                  final currentId = widget.document.documentId;
                                  final navList =
                                      await controller.prepareNavigationList(
                                    preferDocumentId: currentId,
                                  );
                                  DocumentModel? prevDoc =
                                      controller.goToPreviousDocument(
                                          currentDocumentId: currentId);
                                  if (prevDoc != null) {
                                    Navigator.of(context).pop();
                                    Get.delete<DocumentDetailsControllerWared>(
                                        tag: _controllerTag);
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            DocumentDetailsPageWared(
                                          document: prevDoc,
                                          documentList: navList,
                                          source: widget.source,
                                        ),
                                      ),
                                    );
                                  }
                                },
                              ),
                              const SizedBox(width: 10),
                              NavDocButton(
                                icon: Icons.arrow_forward_ios_rounded,
                                label: 'التالي',
                                tooltip: 'المكاتبة التالية',
                                disabled: controller.nextIsDisabled,
                                isTrailing: true,
                                height: _isRecentLike
                                    ? recentNavHeight
                                    : null,
                                onTap: () async {
                                  final currentId = widget.document.documentId;
                                  final navList =
                                      await controller.prepareNavigationList(
                                    preferDocumentId: currentId,
                                  );
                                  DocumentModel? nextDoc =
                                      controller.goToNextDocument(
                                          currentDocumentId: currentId);
                                  if (nextDoc != null) {
                                    Navigator.of(context).pop();
                                    Get.delete<DocumentDetailsControllerWared>(
                                        tag: _controllerTag);
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            DocumentDetailsPageWared(
                                          document: nextDoc,
                                          documentList: navList,
                                          source: widget.source,
                                        ),
                                      ),
                                    );
                                  }
                                },
                              ),
                              const SizedBox(
                                width: 12,
                              ),
                            ],
                          )),
                    ],
                  ),
                ),
              ],

              Tooltip(
                message: 'دليل أزرار المكاتبة',
                child: IconButton(
                  key: tourService.docHelpButtonKey,
                  icon: Icon(
                    Icons.tour_outlined,
                    color: isDark ? Colors.white70 : AppColor.primaryColor,
                    size: 26,
                  ),
                  onPressed: () {
                    tourService.showDocumentDetailsTour(context, force: true);
                  },
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: Builder(
            builder: (context) {
              final tabController = DefaultTabController.of(context);
              return AnimatedBuilder(
                animation: tabController,
                builder: (context, _) {
                  // IndexedStack يحافظ على حالة تبويب المكاتبة (توقيع/قلم/تأشيرات)
                  // عند التحويل لبيانات المكاتبة أو أي تاب آخر.
                  return IndexedStack(
                    index: tabController.index,
                    sizing: StackFit.expand,
                    children: [
                      DocumentWared(
                        controller: controller,
                        onReopenForEdit: isArchive
                            ? () => _handleReopenDocumentForEdit(context)
                            : null,
                      ),
                      DocumentInfoTabWared(
                          ManagerLevel: controller.managerLevel,
                          theme: theme,
                          document: widget.document,
                          controller: controller),
                      AttachmentWared(
                        controller: controller,
                        selectedFilePath: selectedFilePath,
                        selectedFileExtention: selectedFileExtention,
                      ),
                      ReferredWared(
                        controller: controller,
                        selectedFilePath: selectedFilePath,
                        selectedFileExtention: selectedFileExtention,
                      ),
                      DistributionPathWared(
                        controller: controller,
                        document: widget.document,
                        theme: theme,
                      ),
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: panelBorder, width: 1),
                          color: panelColor,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        width: Get.width,
                        margin: const EdgeInsets.all(12),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final height = constraints.maxHeight;
                            final width = constraints.maxWidth;
                            return Row(children: [
                              Column(
                                children: [
                                  DistributionTap(
                                      up: true,
                                      height: height,
                                      isSelected: isSelected,
                                      theme: theme,
                                      onTap: () {
                                        setState(() {
                                          _userSwitchedDistributionTab = true;
                                          isSelected = true;
                                          officerDistributionTable = true;
                                        });
                                      }),
                                  DistributionTap(
                                      up: false,
                                      onTap: () {
                                        setState(() {
                                          _userSwitchedDistributionTab = true;
                                          isSelected = false;
                                          officerDistributionTable = false;
                                        });
                                      },
                                      height: height,
                                      isSelected: !isSelected,
                                      theme: theme),
                                ],
                              ),
                              DistributionContent(
                                  controller: controller,
                                  searchController: _searchController,
                                  officerDistributionTable:
                                      officerDistributionTable,
                                  height: height,
                                  width: width),
                            ]);
                          },
                        ),
                      ),
                      if (!isArchive && controller.isLeadership)
                        const TasheraPage(),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    ),
  );
}

  if (isArchive) {
    return buildPage(
      DocumentsDetailsTabs.resolveTabCount(
        documentType: 'wared',
        isArchive: true,
        showTasheratTab: false,
      ),
    );
  }

  return Obx(() {
    final tabCount = DocumentsDetailsTabs.resolveTabCount(
      documentType: 'wared',
      isArchive: false,
      showTasheratTab: controller.isLeadership,
    );
    return buildPage(tabCount);
  });
}

  bool _hasWaredDecisionOrOpinion() {
    final docs = controller.documents;
    final idx = controller.currentDocumentIndex.value;
    final doc =
        (idx >= 0 && idx < docs.length) ? docs[idx] : widget.document;
    return _hasMeaningfulNotes(doc.managerNotes) ||
        _hasMeaningfulNotes(doc.deputyNotes);
  }

  bool _hasMeaningfulNotes(String? note) {
    final value = (note ?? '').trim();
    if (value.isEmpty) return false;
    if (value.toLowerCase() == 'null') return false;
    return true;
  }
}
