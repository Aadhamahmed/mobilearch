// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/model/document_model._sader.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/sader/attachment_sader.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/sader/document_info_tab_sader.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/sader/document_sader.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/documents_details_tabs.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/nav_doc_button.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/sader/reffered_sader.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/sader/time_line_sader.dart';
import 'package:newmsdcarcheive/view/widgets/file_metadata_dialog.dart';

import '../../controller/document_details_controller_sader.dart';
import '../../controller/inbox_controller_sader.dart';
import '../../controller/inbox_controller_sader_archive.dart';
import '../../core/constant/color.dart';
import '../../core/database/sader_inbox_scope.dart';
import '../../core/services/workflow_tour_service.dart';
import '../../core/services/services.dart';

class DocumentDetailsPageSader extends StatefulWidget {
  final DocumentModelSader document;
  final List<DocumentModelSader> documentList;
  final SaderInboxSource source;

  const DocumentDetailsPageSader({
    super.key,
    required this.document,
    required this.documentList,
    this.source = SaderInboxSource.recent,
  });

  @override
  State<DocumentDetailsPageSader> createState() =>
      _DocumentDetailsPageSaderState();
}

class _DocumentDetailsPageSaderState extends State<DocumentDetailsPageSader> {
  WorkflowTourService get tourService => Get.isRegistered<WorkflowTourService>()
      ? Get.find<WorkflowTourService>()
      : Get.put(WorkflowTourService());

  late final DocumentDetailsControllerSader controller;
  bool isSelected = true;
  bool officerDistributionTable = true;

  @override
  void initState() {
    super.initState();
    tourService.saderDocNavButtonsKey = GlobalKey();
    // إنشاء وحدة تحكم جديدة في كل مرة
    controller =
        Get.put(DocumentDetailsControllerSader(), tag: "${widget.document.id}");
    controller.setInboxScope(SaderInboxScope.fromSource(widget.source));

    // تهيئة البيانات لضمان حالة جديدة
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      controller.setDocumentList(
        widget.documentList,
        widget.document,
      );

      controller.unzipDocument(widget.document);
      await controller.loadAttachments();
      await controller.loadRelatedDocuments();

      if (mounted && widget.source == SaderInboxSource.recent) {
        _checkAndTriggerSaderDocDetailsTour();
      }
    });
  }

  void _checkAndTriggerSaderDocDetailsTour() {
    final prefs = Get.isRegistered<MyServices>()
        ? Get.find<MyServices>().sharedPreferences
        : null;
    if (prefs != null && tourService.hasSeenSaderDocDetailsTour(prefs)) {
      return;
    }

    void tryShowTour() {
      if (!mounted) return;
      Future.delayed(const Duration(milliseconds: 750), () {
        if (mounted) {
          tourService.showSaderDocumentDetailsTour(context, force: false);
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

  RxString selectedFilePath = ''.obs;
  RxString selectedFileExtention = ''.obs;

  /// تحديث صندوق الصادر اللي جاية منه المكاتبة (حديثاً أو أرشيف).
  Future<void> _refreshSourceInbox() async {
    try {
      if (widget.source == SaderInboxSource.archive) {
        if (Get.isRegistered<InboxControllerSaderArchive>()) {
          await Get.find<InboxControllerSaderArchive>().reloadFromDbAfterSync();
        }
        return;
      }
      await Get.find<InboxControllerSader>().applyAllFilters();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final theme = Get.theme;
    final isDark = theme.brightness == Brightness.dark;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 5,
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
                  //           ? "مكاتبة صادرة بتاريخ ${widget.document.documentDate}"
                  //           : "مكاتبة صادرة رقم ${widget.document.documentNumber} بتاريخ ${widget.document.documentDate}",
                  //       style:
                  //           theme.textTheme.titleMedium!.copyWith(fontSize: 20),
                  //     ),
                  //   ],
                  // ),
                  Flexible(
                    child: Tooltip(
                      message: widget.document.documentTitle,
                      waitDuration: const Duration(milliseconds: 300),
                      child: Text(
                        widget.document.documentTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                        textAlign: TextAlign.right,
                        style: theme.textTheme.titleMedium!
                            .copyWith(fontSize: 16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(60),
              child: Obx(
                () => KeyedSubtree(
                  key: tourService.saderDocTabsKey,
                  child: DocumentsDetailsTabs(
                    documentType: 'sader',
                    attachmentsCount: controller.relatedAttachments.length,
                  ),
                ),
              ),
            ),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              iconSize: 35,
              color: isDark ? Colors.white70 : Colors.grey[600],
              onPressed: () async {
                // Refresh the parent inbox controller before going back
                await _refreshSourceInbox();
                if (!context.mounted) return;
                Navigator.of(context).maybePop();
              },
              tooltip: 'رجوع',
            ),
            actions: [
              Obx(() {
                if (controller.mainDocument.isNotEmpty) {
                  return IconButton(
                    onPressed: () {
                      final filePath = controller.mainDocument.first['file_path'];
                      final fileName = filePath.split('/').last;
                      FileMetadataDialog.show(
                        filePath: filePath,
                        fileName: fileName,
                      );
                    },
                    icon: Icon(
                      Icons.info_outline,
                      color: isDark ? Colors.white : AppColor.primaryColor,
                      size: 28,
                    ),
                    tooltip: 'عرض تفاصيل الملف',
                  );
                }
                return const SizedBox.shrink();
              }),
              KeyedSubtree(
                key: tourService.saderDocNavButtonsKey,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Obx(() {
                      final total = controller.documents.length;
                      if (total <= 0) {
                        return const SizedBox.shrink();
                      }
                      final remaining = total - controller.currentDocumentIndex.value;
                      return Container(
                        margin: EdgeInsets.symmetric(
                          horizontal: MediaQuery.of(context).size.width * 0.01,
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 60,
                          maxWidth: 120,
                          minHeight: 40,
                          maxHeight: 60,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: MediaQuery.of(context).size.width * 0.02,
                          vertical: MediaQuery.of(context).size.height * 0.01,
                        ),
                        decoration: BoxDecoration(
                          color: const Color.fromARGB(255, 73, 142, 188)
                              .withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: AppColor.primaryColor.withValues(alpha: 0.3)),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                  width:
                                      MediaQuery.of(context).size.width * 0.01),
                              Text(
                                '$remaining',
                                style: TextStyle(
                                  fontSize:
                                      MediaQuery.of(context).size.width * 0.035,
                                  color: isDark
                                      ? AppColor.secondaryColor
                                      : AppColor.primaryColor,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(
                                  width:
                                      MediaQuery.of(context).size.width * 0.01),
                              Text(
                                'من $total',
                                style: TextStyle(
                                  fontSize:
                                      MediaQuery.of(context).size.width * 0.04,
                                  color:
                                      isDark ? Colors.white70 : Colors.grey[600],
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
                              onTap: () async {
                                DocumentModelSader? prevDoc =
                                    controller.goToPreviousDocument(
                                        currentId: widget.document.id!);
                                if (prevDoc != null) {
                                  // Refresh inbox before navigation
                                  await _refreshSourceInbox();
                                  if (!context.mounted) return;

                                  // إغلاق الصفحة الحالية وحذف وحدة التحكم
                                  Navigator.of(context).pop();
                                  Get.delete<DocumentDetailsControllerSader>(
                                      tag: "${widget.document.id}");

                                  // فتح صفحة جديدة بالمكاتبة السابقة
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (context) => DocumentDetailsPageSader(
                                        document: prevDoc,
                                        documentList: widget.documentList,
                                        source: widget.source,
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                            const SizedBox(
                              width: 10,
                            ),
                            NavDocButton(
                              icon: Icons.arrow_forward_ios_rounded,
                              label: 'التالي',
                              tooltip: 'المكاتبة التالية',
                              disabled: controller.nextIsDisabled,
                              isTrailing: true,
                              onTap: () async {
                                DocumentModelSader? nextDoc = controller
                                    .goToNextDocument(currentId: widget.document.id!);
                                if (nextDoc != null) {
                                  // Refresh inbox before navigation
                                  await _refreshSourceInbox();
                                  if (!context.mounted) return;

                                  // إغلاق الصفحة الحالية وحذف وحدة التحكم
                                  Navigator.of(context).pop();
                                  Get.delete<DocumentDetailsControllerSader>(
                                      tag: "${widget.document.id}");

                                  // فتح صفحة جديدة بالمكاتبة التالية
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (context) => DocumentDetailsPageSader(
                                        document: nextDoc,
                                        documentList: widget.documentList,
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
              Tooltip(
                message: 'دليل أزرار المكاتبة',
                child: IconButton(
                  key: tourService.saderDocHelpButtonKey,
                  icon: Icon(
                    Icons.tour_outlined,
                    color: isDark ? Colors.white70 : AppColor.primaryColor,
                    size: 26,
                  ),
                  onPressed: () {
                    tourService.showSaderDocumentDetailsTour(context, force: true);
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
                  // IndexedStack يحافظ على حالة تبويب المكاتبة عند التحويل بين التبويبات.
                  return IndexedStack(
                    index: tabController.index,
                    sizing: StackFit.expand,
                    children: [
                      DocumentSader(controller: controller),
                      DocumentInfoTabSader(
                          theme: theme,
                          document: widget.document,
                          controller: controller),
                      AttachmentSader(
                        controller: controller,
                        selectedFilePath: selectedFilePath,
                        selectedFileExtention: selectedFileExtention,
                      ),
                      TimeLineSader(controller: controller),
                      ReferredSader(
                        controller: controller,
                        selectedFilePath: selectedFilePath,
                        selectedFileExtention: selectedFileExtention,
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
