import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/tab_row.dart';

class DocumentsDetailsTabs extends StatelessWidget {
  final String documentType; // 'sader' or 'wared'
  final int attachmentsCount;
  final bool isArchive;

  const DocumentsDetailsTabs({
    super.key,
    required this.documentType,
    this.attachmentsCount = 0,
    this.isArchive = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      color: isDark ? const Color(0xFF1E3A4A) : AppColor.backgroundColor,
      child: TabBar(
        isScrollable: false,
        physics: const NeverScrollableScrollPhysics(),
        indicatorColor: AppColor.secondaryColor,
        labelColor: isDark ? Colors.white : AppColor.primaryColor,
        unselectedLabelColor: isDark ? Colors.white60 : Colors.grey,
        indicatorWeight: 4,
        labelStyle: TextStyle(
          fontWeight: FontWeight.bold,
          color: isDark ? Colors.white : AppColor.primaryColor,
          fontSize: 20,
        ),
        unselectedLabelStyle: TextStyle(
          fontWeight: FontWeight.normal,
          color: isDark ? Colors.white60 : Colors.grey,
          fontSize: 18,
        ),
        tabs: [
          const TabRow(
            icon: Icons.description_outlined,
            selectedIcon: Icons.description,
            label: 'المكاتبة',
          ),
          const TabRow(
              icon: Icons.info_outline,
              selectedIcon: Icons.info,
              label: 'بيانات المكاتبة'),
          TabRow(
              icon: Icons.attach_file_outlined,
              selectedIcon: Icons.attach_file,
              label: 'المرفقات',
              badgeCount: attachmentsCount),
          if (documentType != 'sader' && !isArchive)
            const TabRow(
                icon: Icons.note_alt_outlined,
                selectedIcon: Icons.note_alt,
                label: 'التأشيرات'),
          TabRow(
              icon: documentType == 'sader'
                  ? Icons.schedule_outlined
                  : Icons.account_tree_outlined,
              selectedIcon:
                  documentType == 'sader' ? Icons.schedule : Icons.account_tree,
              label: documentType == 'sader' ? 'المخطط الزمني' : 'التوزيعات'),
          const TabRow(
              icon: Icons.reply_outlined,
              selectedIcon: Icons.reply,
              label: 'إيماءً'),
        ],
      ),
    );
  }
}
