// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/tashera_item_row.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/tashera_header_table.dart';

class TasheraTable extends StatelessWidget {
  const TasheraTable({
    super.key,
    required this.height,
    required this.width,
    required this.controller,
  });

  final double height;
  final double width;
  final DocumentDetailsControllerWared controller;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return LayoutBuilder(builder: (context, constraints) {
      return Container(
        margin: const EdgeInsets.only(
          top: 12,
        ),
        decoration: BoxDecoration(
          border: Border.all(
            color: isDark ? Colors.white24 : Colors.grey,
            width: 1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            TasheraHeaderTable(
              width: width,
            ),
            Divider(
              thickness: 1,
              height: 0,
              color: isDark ? Colors.white24 : null,
            ),
            Expanded(
              child: Obx(() {
                final String searchQuery =
                    controller.tasheratSearchQuery.value.trim().toLowerCase();
                final List<Map<String, dynamic>> items = searchQuery.isEmpty
                    ? controller.tasheratList.toList()
                    : controller.tasheratList.where((t) {
                        final text = (t['tasherat_name'] ??
                                t['tasherat_content'] ??
                                t['text'] ??
                                '')
                            .toString()
                            .toLowerCase();
                        return text.contains(searchQuery);
                      }).toList();

                return items.isNotEmpty
                    ? ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final tasherat = items[index];
                          return TasheraItemRow(
                            width: width,
                            tasherat: tasherat,
                            searchQuery: searchQuery,
                            controller: controller,
                          );
                        },
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            searchQuery.isEmpty
                                ? "لم يتم استخراج البيانات الرئيسية"
                                : "لا توجد نتائج للبحث",
                            style: TextStyle(
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                          ),
                        ],
                      );
              }),
            ),
          ],
        ),
      );
    });
  }
}
