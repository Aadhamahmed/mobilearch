// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:get/get_state_manager/get_state_manager.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/distribution_table.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/search_bar_document.dart';

/// محتوى تبويب التوزيعات — أي اختيار بيتحفظ تلقائياً في SQLite،
/// وزر «حفظ» بيأكّد الحفظ ويعلّم المكاتبة للرفع.
class DistributionContent extends StatelessWidget {
  const DistributionContent({
    super.key,
    required this.controller,
    required TextEditingController searchController,
    required this.officerDistributionTable,
    required this.height,
    required this.width,
  }) : _searchController = searchController;

  final DocumentDetailsControllerWared controller;
  final TextEditingController _searchController;
  final bool officerDistributionTable;
  final double height;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(mainAxisAlignment: MainAxisAlignment.start, children: [
          Obx(
            () => Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SearchBarDocument(
                    controller: controller,
                    searchController: _searchController),
                controller.selectedOfficers.isNotEmpty ||
                        controller.selectedBranches.isNotEmpty
                    ? controller.isReadOnly
                        ? const SizedBox.shrink()
                        : ElevatedButton(
                        onPressed: () async {
                          await controller.saveDistribution();
                          if (controller.inboxSource.isDirectionBranch) {
                            await controller.refreshSourceInbox();
                            controller.enqueueSyncAfterSave(
                              syncContext: 'حفظ وتوزيع (وارد اتجاه/الفرع)',
                            );
                          } else {
                            showStatusSnackbar("تم الحفظ", "تم الحفظ بنجاح");
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF195A8C),
                          padding: const EdgeInsets.symmetric(
                              vertical: 10, horizontal: 20),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8.0),
                          ),
                        ),
                        child: const Row(
                          children: [
                            AutoSizeText(
                              "حفظ",
                              style: TextStyle(
                                  fontSize: 15,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: 'Cairo'),
                              maxLines: 1,
                              minFontSize: 5,
                            ),
                            SizedBox(width: 8),
                            Icon(
                              Icons.save,
                              color: Colors.white,
                              size: 20,
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ],
            ),
          ),
          Expanded(
            child: DistributionTable(
                up: !officerDistributionTable,
                height: height,
                width: width,
                controller: controller),
          )
        ]),
      ),
    );
  }
}
