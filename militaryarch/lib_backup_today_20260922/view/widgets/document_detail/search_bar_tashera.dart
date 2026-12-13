import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';

class SearchBarTashera extends StatelessWidget {
  const SearchBarTashera({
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
    final iconColor = isDark ? Colors.white70 : Colors.grey.shade600;

    return SizedBox(
      width: Get.width * 0.2,
      height: Get.height * 0.055,
      child: TextField(
        controller: _searchController,
        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        decoration: InputDecoration(
          fillColor: fillColor,
          filled: true,
          hintText: "بحث في التأشيرات",
          hintStyle: TextStyle(color: isDark ? Colors.white54 : null),
          suffixIcon: IconButton(
            icon: Icon(Icons.search, color: iconColor),
            onPressed: () {
              controller.searchTasherat(_searchController.text);
            },
          ),
          prefixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.clear, color: iconColor),
                  onPressed: () {
                    _searchController.clear();
                    controller.searchTasherat('');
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
        onChanged: controller.searchTasherat,
        onSubmitted: controller.searchTasherat,
      ),
    );
  }
}
