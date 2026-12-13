// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/highlighted_text.dart';

class BranchItemRow extends StatelessWidget {
  const BranchItemRow({
    super.key,
    required this.width,
    required this.branch,
    required this.officerHeader,
    required this.searchQuery,
    required this.controller,
  });

  final double width;
  final dynamic branch;
  final bool officerHeader;
  final String searchQuery;
  final DocumentDetailsControllerWared controller;

  @override
  Widget build(BuildContext context) {
    final branchName =
        branch.branchName == "null" ? "بدون فرع" : branch.branchName;

    return Obx(() {
      // Get the updated branch from the controller's list to ensure reactivity
      final currentBranch = controller.branches.firstWhere(
          (b) => b.branchCode == branch.branchCode,
          orElse: () => branch);

      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: currentBranch.isSelected && !controller.isReadOnly
              ? Colors.blue.withValues(alpha: 0.15)
              : Colors.transparent,
          border: currentBranch.isSelected && !controller.isReadOnly
              ? Border.all(color: Colors.blue.withValues(alpha: 0.5), width: 1)
              : null,
          boxShadow: currentBranch.isSelected && !controller.isReadOnly
              ? [
                  BoxShadow(
                    color: Colors.blue.withValues(alpha: 0.1),
                    blurRadius: 3,
                    offset: const Offset(0, 1),
                  )
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            GestureDetector(
              onTap: controller.isReadOnly
                  ? null
                  : () {
                      // Handle row tap
                      // النائب لا يستطيع تعديل توزيعات المدير
                      bool isFromManager = (currentBranch.isFromManager == "1" ||
                          currentBranch.isFromManager == "1.0");
                      bool isDeputy = controller.managerLevel.value == "2";

                      if (isDeputy && isFromManager) {
                        // النائب يحاول تعديل توزيعة من المدير → منع
                        return;
                      }

                      controller.toggleBranchSelection(currentBranch);
                    },
              child: Row(
                children: [
                  SizedBox(
                    width: width * 0.04,
                    child: controller.isReadOnly
                        ? const SizedBox.shrink()
                        : Checkbox(
                            value: currentBranch.isSelected,
                            activeColor: () {
                          // تحديد لون الـ checkbox بناءً على المنطق الجديد
                          bool isOriginal =
                              (currentBranch.isFromManager == "1" ||
                                      currentBranch.isFromManager == "1.0") ||
                                  (currentBranch.isFromDeputy == "1" ||
                                      currentBranch.isFromDeputy == "1.0");

                          if (isOriginal) {
                            var currentDoc = controller.documents[
                                controller.currentDocumentIndex.value];
                            if (controller.managerLevel.value == "1") {
                              // مدير → توزيعات من نائب خضراء
                              if (currentDoc.fromDeputy == "1" ||
                                  currentDoc.fromDeputy == "1.0") {
                                return AppColor.pdfBurnGreen;
                              }
                            } else if (controller.managerLevel.value == "2") {
                              // نائب → توزيعات من مدير حمراء
                              if (currentDoc.fromManager == "1" ||
                                  currentDoc.fromManager == "1.0") {
                                return const Color.fromARGB(255, 235, 0, 0);
                              }
                            }
                          }
                          return Colors.blue; // توزيعة جديدة → أزرق
                        }(),
                        onChanged: (value) {
                          // النائب لا يستطيع تعديل توزيعات المدير
                          bool isFromManager =
                              (currentBranch.isFromManager == "1" ||
                                  currentBranch.isFromManager == "1.0");
                          bool isDeputy = controller.managerLevel.value == "2";

                          if (isDeputy && isFromManager) {
                            // النائب يحاول تعديل توزيعة من المدير → منع
                            return;
                          }

                          // Toggle selection and reorder the list
                          controller.toggleBranchSelection(currentBranch);
                        }),
                  ),
                  SizedBox(
                    width: width * 0.40,
                    child: HighlightedText(
                      text: branchName,
                      query: searchQuery,
                      textColor: () {
                        bool isOriginal = (currentBranch.isFromManager == "1" ||
                                currentBranch.isFromManager == "1.0") ||
                            (currentBranch.isFromDeputy == "1" ||
                                currentBranch.isFromDeputy == "1.0");

                        if (isOriginal) {
                          var currentDoc = controller
                              .documents[controller.currentDocumentIndex.value];
                          if (controller.managerLevel.value == "1") {
                            // مدير → توزيعات من نائب خضراء
                            if (currentDoc.fromDeputy == "1" ||
                                currentDoc.fromDeputy == "1.0") {
                              return AppColor.pdfBurnGreen;
                            }
                          } else if (controller.managerLevel.value == "2") {
                            // نائب → توزيعات من مدير حمراء
                            if (currentDoc.fromManager == "1" ||
                                currentDoc.fromManager == "1.0") {
                              return Colors.red;
                            }
                          }
                        }
                        return null; // اللون الافتراضي
                      }(),
                    ),
                  ),
                ],
              ),
            ),
            currentBranch.isSelected
                ? SizedBox(
                    width: width * 0.20,
                    child: controller.isReadOnly
                        ? Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 4, horizontal: 16),
                              decoration: BoxDecoration(
                                color: currentBranch.distributionType == 1
                                    ? const Color(0xFF195A8C)
                                    : (Theme.of(context).brightness ==
                                            Brightness.dark
                                        ? const Color(0xFF243B4D)
                                        : Colors.grey.shade600),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(
                                currentBranch.distributionType == 1
                                    ? "أساسي"
                                    : "معلومية",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          )
                        : Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    // النائب لا يستطيع تعديل توزيعات المدير
                                    bool isFromManager =
                                        (currentBranch.isFromManager == "1" ||
                                            currentBranch.isFromManager ==
                                                "1.0");
                                    bool isDeputy =
                                        controller.managerLevel.value == "2";

                                    if (isDeputy && isFromManager) {
                                      // النائب يحاول تعديل توزيعة من المدير → منع
                                      return;
                                    }

                                    if (currentBranch.isSelected &&
                                        currentBranch.distributionType != 1) {
                                      // Use the new synchronized method
                                      controller.updateDistributionType(
                                          currentBranch, 1);
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 5, horizontal: 3),
                                    decoration: BoxDecoration(
                                      color: () {
                                        if (currentBranch.distributionType !=
                                            1) {
                                          return Colors.white;
                                        }

                                        bool isOriginal =
                                            (currentBranch.isFromManager ==
                                                        "1" ||
                                                    currentBranch
                                                            .isFromManager ==
                                                        "1.0") ||
                                                (currentBranch.isFromDeputy ==
                                                        "1" ||
                                                    currentBranch
                                                            .isFromDeputy ==
                                                        "1.0");

                                        if (isOriginal) {
                                          var currentDoc = controller.documents[
                                              controller
                                                  .currentDocumentIndex.value];
                                          if (controller.managerLevel.value ==
                                              "1") {
                                            if (currentDoc.fromDeputy == "1" ||
                                                currentDoc.fromDeputy ==
                                                    "1.0") {
                                              return AppColor.pdfBurnGreen;
                                            }
                                          } else if (controller
                                                  .managerLevel.value ==
                                              "2") {
                                            if (currentDoc.fromManager == "1" ||
                                                currentDoc.fromManager ==
                                                    "1.0") {
                                              return Colors.red;
                                            }
                                          }
                                        }
                                        return const Color(
                                            0xFF195A8C); // أزرق للتوزيعات الجديدة
                                      }(),
                                      borderRadius:
                                          const BorderRadius.horizontal(
                                              right: Radius.circular(20)),
                                      border: Border.all(
                                        color: Colors.grey.shade300,
                                        width: 1,
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      "أساسي",
                                      style: TextStyle(
                                        color:
                                            currentBranch.distributionType == 1
                                                ? Colors.white
                                                : Colors.grey.shade600,
                                        fontSize: 12,
                                        fontWeight:
                                            currentBranch.distributionType == 1
                                                ? FontWeight.bold
                                                : FontWeight.normal,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    // النائب لا يستطيع تعديل توزيعات المدير
                                    bool isFromManager =
                                        (currentBranch.isFromManager == "1" ||
                                            currentBranch.isFromManager ==
                                                "1.0");
                                    bool isDeputy =
                                        controller.managerLevel.value == "2";

                                    if (isDeputy && isFromManager) {
                                      // النائب يحاول تعديل توزيعة من المدير → منع
                                      return;
                                    }

                                    if (currentBranch.isSelected &&
                                        currentBranch.distributionType != 0) {
                                      // Use the new synchronized method
                                      controller.updateDistributionType(
                                          currentBranch, 0);
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 5, horizontal: 3),
                                    decoration: BoxDecoration(
                                      color: () {
                                        if (currentBranch.distributionType !=
                                            0) {
                                          return Colors.white;
                                        }

                                        bool isOriginal =
                                            (currentBranch.isFromManager ==
                                                        "1" ||
                                                    currentBranch
                                                            .isFromManager ==
                                                        "1.0") ||
                                                (currentBranch.isFromDeputy ==
                                                        "1" ||
                                                    currentBranch
                                                            .isFromDeputy ==
                                                        "1.0");

                                        if (isOriginal) {
                                          var currentDoc = controller.documents[
                                              controller
                                                  .currentDocumentIndex.value];
                                          if (controller.managerLevel.value ==
                                              "1") {
                                            if (currentDoc.fromDeputy == "1" ||
                                                currentDoc.fromDeputy ==
                                                    "1.0") {
                                              return AppColor.pdfBurnGreen;
                                            }
                                          } else if (controller
                                                  .managerLevel.value ==
                                              "2") {
                                            if (currentDoc.fromManager == "1" ||
                                                currentDoc.fromManager ==
                                                    "1.0") {
                                              return Colors.red;
                                            }
                                          }
                                        }
                                        return const Color(
                                            0xFF195A8C); // أزرق للتوزيعات الجديدة
                                      }(),
                                      borderRadius:
                                          const BorderRadius.horizontal(
                                              left: Radius.circular(20)),
                                      border: Border.all(
                                        color: Colors.grey.shade300,
                                        width: 1,
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      "معلومية",
                                      style: TextStyle(
                                        color:
                                            currentBranch.distributionType == 0
                                                ? Colors.white
                                                : Colors.grey.shade600,
                                        fontSize: 12,
                                        fontWeight:
                                            currentBranch.distributionType == 0
                                                ? FontWeight.bold
                                                : FontWeight.normal,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                  )
                : const SizedBox.shrink(),
            // Assignment End Date Column
          ],
        ),
      );
    });
  }
}
