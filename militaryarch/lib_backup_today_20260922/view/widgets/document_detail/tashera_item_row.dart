// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class TasheraItemRow extends StatelessWidget {
  const TasheraItemRow({
    super.key,
    required this.width,
    required this.tasherat,
    required this.searchQuery,
    required this.controller,
  });

  final double width;
  final Map<String, dynamic> tasherat;
  final String searchQuery;
  final DocumentDetailsControllerWared controller;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bool isSelected = tasherat['isSelected'] == true;
    final String tasheratText = tasherat['tasherat_name'] ?? '';
    final textColor = isDark ? Colors.white : Colors.black87;
    final rowColor = isSelected
        ? (isDark
            ? AppColor.secondaryColor.withValues(alpha: 0.2)
            : const Color(0xFFE3F2FD))
        : (isDark ? const Color(0xFF1E3A4A) : Colors.white);
    final borderColor =
        isDark ? Colors.white24 : Colors.grey.shade300;

    return Container(
      height: 60,
      decoration: BoxDecoration(
        color: rowColor,
        border: Border(
          bottom: BorderSide(color: borderColor, width: 0.5),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
              alignment: Alignment.centerRight,
              child: Text(
                tasheratText,
                style: TextStyle(
                  fontSize: 16,
                  fontFamily: 'Cairo',
                  color: textColor,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
              ),
            ),
          ),
          // Delete button column
          Container(
            width: 60,
            alignment: Alignment.center,
            child: IconButton(
              onPressed: () {
                _showDeleteConfirmation(context);
              },
              icon: const Icon(
                Icons.delete,
                color: Colors.red,
                size: 26,
              ),
              tooltip: "حذف التأشيرة",
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteConfirmation(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E3A4A) : null,
          title: Text(
            'تأكيد الحذف',
            style: TextStyle(
              fontFamily: 'Cairo',
              color: isDark ? Colors.white : null,
            ),
          ),
          content: Text(
            'هل أنت متأكد من حذف هذه التأشيرة؟',
            style: TextStyle(
              fontFamily: 'Cairo',
              color: isDark ? Colors.white70 : null,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text(
                'إلغاء',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  color: isDark ? Colors.white70 : null,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                controller.deleteTasherat(
                  tasheratId: tasherat['id'] as int?,
                  tasheratCode: tasherat['tasherat_code']?.toString(),
                );
                Navigator.of(context).pop();
              },
              child: const Text(
                'حذف',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  color: Colors.red,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
