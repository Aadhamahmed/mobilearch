// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';

class SearchBarDocument extends StatelessWidget {
  const SearchBarDocument({
    super.key,
    required TextEditingController searchController,
    required this.controller,
  }) : _searchController = searchController;

  final TextEditingController _searchController;
  final DocumentDetailsControllerWared controller;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fillColor =
        isDark ? const Color(0xFF243B4D) : const Color(0xffECEFF5);
    final hintColor = isDark ? Colors.white54 : Colors.grey[600];
    final iconColor = isDark ? Colors.white70 : Colors.grey[600];

    return SizedBox(
      width: Get.width * 0.2,
      height: Get.height * 0.055,
      child: TextField(
        controller: _searchController,
        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        decoration: InputDecoration(
          fillColor: fillColor,
          filled: true,
          hintText: "بحث",
          hintStyle: TextStyle(color: hintColor),
          suffixIcon: IconButton(
            icon: Icon(Icons.search, color: iconColor),
            onPressed: () {
              controller.searchOfficersAndBranches(_searchController.text);
            },
          ),
          prefixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.clear, color: iconColor),
                  onPressed: () {
                    _searchController.clear();
                    controller.searchOfficersAndBranches('');
                  },
                )
              : null,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide.none,
          ),
          contentPadding:
              const EdgeInsets.symmetric(vertical: 0, horizontal: 8),
        ),
        onChanged: (value) {
          controller.searchOfficersAndBranches(value);
        },
        onSubmitted: (value) {
          controller.searchOfficersAndBranches(value);
        },
      ),
    );
  }
}
