// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/search_bar_document.dart';

class HeaderDistribution extends StatelessWidget {
  const HeaderDistribution({
    super.key,
    required this.controller,
    required TextEditingController searchController,
  }) : _searchController = searchController;

  final DocumentDetailsControllerWared controller;
  final TextEditingController _searchController;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        SearchBarDocument(
            controller: controller, searchController: _searchController),
        ElevatedButton(
          onPressed: () async {
            await controller.saveDistribution();
            if (controller.inboxSource.isDirectionBranch) {
              await controller.refreshSourceInbox();
              controller.enqueueSyncAfterSave(
                syncContext: 'حفظ وتوزيع (وارد اتجاه/الفرع)',
              );
            }
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF195A8C),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8.0),
            ),
          ),
          child: const AutoSizeText(
            "حفظ التوزيع",
            style: TextStyle(
                fontSize: 15,
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontFamily: 'Cairo'),
            maxLines: 1,
            minFontSize: 5,
          ),
        )
      ],
    );
  }
}
