import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/inbox_toolbar.dart';

class SearchBarInboxWared extends StatelessWidget {
  const SearchBarInboxWared({
    super.key,
    required TextEditingController searchController,
    required this.onChanged,
    this.width,
  }) : _searchController = searchController;

  final TextEditingController _searchController;
  final ValueChanged<String> onChanged;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final h = InboxToolbarMetrics.heightFor(screenW);
    final font = InboxToolbarMetrics.fontSizeFor(screenW);
    final icon = InboxToolbarMetrics.iconSizeFor(screenW);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fillColor =
        isDark ? const Color(0xFF243B4D) : const Color(0xffECEFF5);

    return SizedBox(
      width: width,
      height: h,
      child: TextField(
        controller: _searchController,
        style: TextStyle(
          color: isDark ? Colors.white : Colors.black87,
          fontSize: font,
        ),
        decoration: InputDecoration(
          fillColor: fillColor,
          filled: true,
          hintText: "بحث",
          hintStyle: TextStyle(
            color: isDark ? Colors.white54 : null,
            fontSize: font,
          ),
          suffixIcon: Icon(
            Icons.search,
            size: icon,
            color: isDark ? Colors.white70 : Colors.grey[600],
          ),
          suffixIconConstraints: BoxConstraints(
            minWidth: h,
            minHeight: h,
          ),
          suffixIconColor: isDark ? Colors.white70 : Colors.grey[600],
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide.none,
          ),
          contentPadding:
              const EdgeInsets.symmetric(vertical: 0, horizontal: 8),
          isDense: true,
        ),
        onChanged: onChanged,
      ),
    );
  }
}
