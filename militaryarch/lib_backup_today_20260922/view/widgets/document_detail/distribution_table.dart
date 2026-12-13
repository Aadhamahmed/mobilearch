// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/wared/branch_item_row.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/officer_header_table.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/officer_item_row.dart';

class DistributionTable extends StatelessWidget {
  const DistributionTable({
    super.key,
    this.up = true,
    required this.height,
    required this.width,
    required this.controller,
  });
  final bool up;
  final double height;
  final double width;
  final DocumentDetailsControllerWared controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      return Container(
        margin: const EdgeInsets.only(
          top: 12,
        ),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey, width: 1),
          borderRadius: BorderRadius.circular(12),
        ),
        width: width * 0.89,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            OfficerHeaderTable(
              width: width,
              officerHeader: up,
            ),
            const Divider(
              thickness: 1,
              height: 0,
            ),
            Expanded(
              child: SizedBox(
                width: width * 0.89,
                child: Obx(() {
                  final String searchQuery = controller.searchQuery.value;
                  final query = searchQuery.trim().toLowerCase();

                  final rawOfficers = controller.isReadOnly
                      ? controller.officers.where((o) => o.isSelected).toList()
                      : controller.officers.toList();
                  final rawBranches = controller.isReadOnly
                      ? controller.branches.where((b) => b.isSelected).toList()
                      : controller.branches.toList();

                  final displayedOfficers = query.isEmpty
                      ? rawOfficers
                      : rawOfficers.where((o) {
                          final name = o.officerName.toLowerCase();
                          final rank = o.rankName.toLowerCase();
                          final branch = (o.branchName ?? '').toLowerCase();
                          return name.contains(query) ||
                              rank.contains(query) ||
                              branch.contains(query);
                        }).toList();

                  final displayedBranches = query.isEmpty
                      ? rawBranches
                      : rawBranches.where((b) {
                          final name = b.branchName.toLowerCase();
                          return name.contains(query);
                        }).toList();

                  final hasItems = up
                      ? displayedOfficers.isNotEmpty
                      : displayedBranches.isNotEmpty;

                  if (!hasItems) {
                    final emptyMsg = controller.isReadOnly
                        ? (up
                            ? "لا توجد توزيعات ضباط لهذه المكاتبة"
                            : "لا توجد توزيعات أفرع لهذه المكاتبة")
                        : "لم يتم استخراج البيانات الرئيسية";
                    return Center(
                      child: Text(
                        emptyMsg,
                        style: TextStyle(
                          fontSize: 15,
                          color: Colors.grey.shade600,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  }

                  return ListView.builder(
                    itemBuilder: (context, index) {
                      if (up) {
                        final officer = displayedOfficers[index];
                        return OfficerItemRow(
                          width: width,
                          officer: officer,
                          up: up,
                          searchQuery: searchQuery,
                          controller: controller,
                        );
                      } else {
                        final branch = displayedBranches[index];
                        return BranchItemRow(
                          width: width,
                          branch: branch,
                          officerHeader: up,
                          searchQuery: searchQuery,
                          controller: controller,
                        );
                      }
                    },
                    itemCount: up
                        ? displayedOfficers.length
                        : displayedBranches.length,
                  );
                }),
              ),
            ),
          ],
        ),
      );
    });
  }
}
