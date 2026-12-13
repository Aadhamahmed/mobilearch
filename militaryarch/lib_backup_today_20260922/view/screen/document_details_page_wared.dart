import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/wared/attachment_wared.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/distribution_content.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/distribution_tap.dart';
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

class DocumentDetailsPageWared extends StatefulWidget {
  final DocumentModel document;
  final List<DocumentModel> documentList;
  final WaredInboxSource source;

  const DocumentDetailsPageWared({
    super.key,
    required this.document,
    required this.documentList,
    this.source = WaredInboxSource.recent,
  });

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
  final TextEditingController _searchController = TextEditingController();

  String get _controllerTag =>
      widget.document.id?.toString() ?? widget.document.documentId;

  bool get isArchive => widget.source == WaredInboxSource.archive;

  @override
  void initState() {
    super.initState();
    tourService.docNavButtonsKey = GlobalKey();
    // إنشاء وحدة تحكم جديدة في كل مرة
    controller =
        Get.put(DocumentDetailsControllerWared(), tag: _controllerTag);

    // تهيئة البيانات لضمان حالة جديدة
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      controller.setInboxScope(WaredInboxScope.fromSource(widget.source));
      controller.setDocumentList(
        widget.documentList,
        widget.document,
      );
      await controller.getManagerLevel();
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
    if (prefs != null && tourService.hasSeenDocDetailsTour(prefs)) {
      return;
    }

    void tryShowTour() {
      if (!mounted) return;
      Future.delayed(const Duration(milliseconds: 750), () {
        if (mounted) {
          tourService.showDocumentDetailsTour(context, force: false);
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

  @override
  Widget build(BuildContext context) {
    final theme = Get.theme;
    final isDark = theme.brightness == Brightness.dark;
    final panelColor =
        isDark ? const Color(0xFF1E3A4A) : Colors.white;
    final panelBorder = isDark ? Colors.white24 : Colors.grey;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: isArchive ? 5 : 6,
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
                  Flexible(
                    child: Obx(() {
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
                  ),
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
                  ),
                ),
              ),
            ),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              iconSize: 35,
              color: isDark ? Colors.white70 : Colors.grey[600],
              onPressed: () async {
                try {
                  await controller.refreshSourceInbox();
                } catch (e) {}
                Navigator.of(context).maybePop();
              },
              tooltip: 'رجوع',
            ),
            actions: [
              KeyedSubtree(
                key: tourService.docNavButtonsKey,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Obx(() {
                      if (controller.remainingDocuments.value <= 0) {
                        return const SizedBox.shrink();
                      }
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
                              .withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: AppColor.primaryColor.withOpacity(0.3)),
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
                                '${controller.remainingDocuments.value}',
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
                                'من ${controller.totalDocuments.value}',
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
                      DocumentWared(controller: controller),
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
                      if (!isArchive) const TasheraPage(),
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
                                          isSelected = true;
                                          officerDistributionTable = true;
                                        });
                                      }),
                                  DistributionTap(
                                      up: false,
                                      onTap: () {
                                        setState(() {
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
                      ReferredWared(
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
