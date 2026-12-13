import 'package:flutter/material.dart';
import 'package:get/get.dart';

class SearchFieldWidget extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback? onSubmitted;
  final String hintText;

  const SearchFieldWidget({
    super.key,
    required this.controller,
    this.onSubmitted,
    this.hintText = 'ابحث...',
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: Get.width * 0.25,
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          hintText: hintText,
          prefixIcon: const Icon(Icons.search),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none,
          ),
          filled: true,
          fillColor: Colors.grey[200],
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
        ),
        onSubmitted: (value) {
          if (onSubmitted != null) {
            onSubmitted!();
          }
        },
      ),
    );
  }
}
