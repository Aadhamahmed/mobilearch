// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/model/officer_model.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/highlighted_text.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/info_tab.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/primary_tab.dart';

class OfficerItemRow extends StatelessWidget {
  const OfficerItemRow({
    super.key,
    required this.width,
    required this.officer,
    required this.up,
    required this.searchQuery,
    required this.controller,
  });

  final double width;
  final OfficerModel officer;
  final bool up;
  final String searchQuery;
  final DocumentDetailsControllerWared controller;

  @override
  Widget build(BuildContext context) {
    final branchName =
        officer.branchName == "null" ? "بدون فرع" : officer.branchName!;

    return Obx(() {
      // Get the updated officer from the controller's list to ensure reactivity
      final currentOfficer = controller.officers.firstWhere(
          (o) => o.officerNid == officer.officerNid,
          orElse: () => officer);

      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: currentOfficer.isSelected && !controller.isReadOnly
              ? Colors.blue.withValues(alpha: 0.15)
              : Colors.transparent,
          border: currentOfficer.isSelected && !controller.isReadOnly
              ? Border.all(color: Colors.blue.withValues(alpha: 0.5), width: 1)
              : null,
          boxShadow: currentOfficer.isSelected && !controller.isReadOnly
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
                      // النائب لا يستطيع تعديل توزيعات المدير
                      bool isFromManager = (currentOfficer.isFromManager == "1" ||
                          currentOfficer.isFromManager == "1.0");
                      bool isDeputy = controller.managerLevel.value == "2";

                      if (isDeputy && isFromManager) {
                        // النائب يحاول تعديل توزيعة من المدير → منع
                        return;
                      }

                      controller.toggleOfficerSelection(currentOfficer);
                    },
              child: Row(
                children: [
                  SizedBox(
                    width: width * 0.04,
                    child: controller.isReadOnly
                        ? const SizedBox.shrink()
                        : Checkbox(
                            value: currentOfficer.isSelected,
                            activeColor: () {
                        bool isFromManager =
                            (currentOfficer.isFromManager == "1" ||
                                currentOfficer.isFromManager == "1.0");
                        bool isFromDeputy =
                            (currentOfficer.isFromDeputy == "1" ||
                                currentOfficer.isFromDeputy == "1.0");

                        if (isFromManager || isFromDeputy) {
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
                              return const Color.fromARGB(255, 235, 0, 0);
                            }
                          }
                        }
                        return Colors.blue;
                      }(),
                      onChanged: (value) {
                        // النائب لا يستطيع تعديل توزيعات المدير
                        bool isFromManager =
                            (currentOfficer.isFromManager == "1" ||
                                currentOfficer.isFromManager == "1.0");
                        bool isDeputy = controller.managerLevel.value == "2";

                        if (isDeputy && isFromManager) {
                          // النائب يحاول تعديل توزيعة من المدير → منع
                          return;
                        }

                        // Toggle selection and reorder the list
                        controller.toggleOfficerSelection(currentOfficer);
                      },
                    ),
                  ),
                  SizedBox(
                    width: width * 0.22,
                    child: HighlightedText(
                      text: currentOfficer.rankName == "null"
                          ? currentOfficer.officerName
                          : "${currentOfficer.rankName} / ${currentOfficer.officerName}",
                      query: searchQuery,
                      textColor: () {
                        bool isFromManager =
                            (currentOfficer.isFromManager == "1" ||
                                currentOfficer.isFromManager == "1.0");
                        bool isFromDeputy =
                            (currentOfficer.isFromDeputy == "1" ||
                                currentOfficer.isFromDeputy == "1.0");

                        if (isFromManager || isFromDeputy) {
                          var currentDoc = controller
                              .documents[controller.currentDocumentIndex.value];
                          if (controller.managerLevel.value == "1") {
                            if (currentDoc.fromDeputy == "1" ||
                                currentDoc.fromDeputy == "1.0") {
                              return AppColor.pdfBurnGreen;
                            }
                          } else if (controller.managerLevel.value == "2") {
                            if (currentDoc.fromManager == "1" ||
                                currentDoc.fromManager == "1.0") {
                              return Colors.red;
                            }
                          }
                        }
                        return null;
                      }(),
                    ),
                  ),
                  SizedBox(
                    width: up ? width * 0.25 : width * 0.52,
                    child: HighlightedText(
                      text: branchName,
                      query: searchQuery,
                      textColor: () {
                        bool isFromManager =
                            (currentOfficer.isFromManager == "1" ||
                                currentOfficer.isFromManager == "1.0");
                        bool isFromDeputy =
                            (currentOfficer.isFromDeputy == "1" ||
                                currentOfficer.isFromDeputy == "1.0");

                        if (isFromManager || isFromDeputy) {
                          var currentDoc = controller
                              .documents[controller.currentDocumentIndex.value];
                          if (controller.managerLevel.value == "1") {
                            if (currentDoc.fromDeputy == "1" ||
                                currentDoc.fromDeputy == "1.0") {
                              return AppColor.pdfBurnGreen;
                            }
                          } else if (controller.managerLevel.value == "2") {
                            if (currentDoc.fromManager == "1" ||
                                currentDoc.fromManager == "1.0") {
                              return Colors.red;
                            }
                          }
                        }
                        return null;
                      }(),
                    ),
                  ),
                ],
              ),
            ),
            if (currentOfficer.isSelected)
              SizedBox(
                width: width * 0.15,
                child: controller.isReadOnly
                    ? Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              vertical: 4, horizontal: 16),
                          decoration: BoxDecoration(
                            color: currentOfficer.distributionType == 1
                                ? const Color(0xFF195A8C)
                                : (Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? const Color(0xFF243B4D)
                                    : Colors.grey.shade600),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            currentOfficer.distributionType == 1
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
                            child: PrimaryTab(
                                currentOfficer: currentOfficer,
                                controller: controller),
                          ),
                          Expanded(
                            child: InfoTab(
                                currentOfficer: currentOfficer,
                                controller: controller),
                          ),
                        ],
                      ),
              )
            else
              const SizedBox.shrink(),
            // Assignment End Date Column
            SizedBox(
              width: width * 0.15,
              child: currentOfficer.isSelected
                  ? (controller.isReadOnly
                      ? Center(
                          child: Text(
                            (currentOfficer.assignmentEndDate != null &&
                                    currentOfficer
                                        .assignmentEndDate!.isNotEmpty)
                                ? currentOfficer.assignmentEndDate!
                                    .split(" ")[0]
                                : "-",
                            style: const TextStyle(
                              fontSize: 14,
                              fontFamily: "cairo",
                              fontWeight: FontWeight.w600,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              icon: Icon(
                                Icons.calendar_today,
                                size: 25,
                                color: currentOfficer.assignmentEndDate != null
                                    ? Colors.blue
                                    : Colors.grey,
                              ),
                              onPressed: () async {
                                DateTime initialDate = DateTime.now();
                                try {
                                  if (currentOfficer.assignmentEndDate !=
                                          null &&
                                      currentOfficer
                                          .assignmentEndDate!.isNotEmpty) {
                                    initialDate = DateTime.parse(
                                        currentOfficer.assignmentEndDate!);
                                  }
                                } catch (e) {
                                  print(
                                      'Error parsing assignment end date: $e');
                                  initialDate = DateTime.now();
                                }

                                final DateTime? picked = await showDatePicker(
                                  context: context,
                                  initialDate: initialDate,
                                  firstDate: DateTime.now(),
                                  lastDate: DateTime.now()
                                      .add(const Duration(days: 365 * 2)),
                                  locale: const Locale('ar', 'SA'),
                                  cancelText: 'إلغاء',
                                  confirmText: 'موافق',
                                );
                                if (picked != null) {
                                  final TimeOfDay? time = await showTimePicker(
                                    context: context,
                                    initialTime: TimeOfDay.now(),
                                  );
                                  if (time != null) {
                                    final DateTime selectedDateTime = DateTime(
                                      picked.year,
                                      picked.month,
                                      picked.day,
                                      time.hour,
                                      time.minute,
                                    );
                                    controller.updateAssignmentEndDate(
                                        currentOfficer,
                                        selectedDateTime.toString());
                                  }
                                }
                              },
                              tooltip: "تاريخ انتهاء التكليف",
                            ),
                            Text(
                              currentOfficer.assignmentEndDate
                                      ?.split(" ")[0] ??
                                  "",
                              style: const TextStyle(
                                fontSize: 14,
                                fontFamily: "cairo",
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ))
                  : const SizedBox.shrink(),
            ),
            SizedBox(
              width: width * 0.05,
              child: currentOfficer.isSelected
                  ? IconButton(
                      icon: Opacity(
                        opacity: (currentOfficer.distributionNote == null ||
                                currentOfficer.distributionNote!.trim().isEmpty)
                            ? 0.3
                            : 1.0,
                        child: Image.asset(
                          "assets/icons/comment.png",
                          width: 30,
                          height: 30,
                        ),
                      ),
                      splashColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                      onPressed: () {
                        controller.showOfficerComments(currentOfficer);
                      },
                      tooltip: controller.isReadOnly ? "عرض التكليف" : "التكليف",
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
    });
  }
}
