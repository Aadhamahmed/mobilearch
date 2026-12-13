import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/tashera_content.dart';

class TasheraPage extends StatefulWidget {
  const TasheraPage({
    super.key,
  });

  @override
  State<TasheraPage> createState() => _TasheraPageState();
}

class _TasheraPageState extends State<TasheraPage> {
  final DocumentDetailsControllerWared controller =
      Get.find<DocumentDetailsControllerWared>();
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Load tasherat data when the page is initialized
    controller.loadTasherat();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final panelColor =
        isDark ? const Color(0xFF1E3A4A) : Colors.white;
    final panelBorder = isDark ? Colors.white24 : Colors.grey;

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: panelBorder, width: 1),
        color: panelColor,
        borderRadius: BorderRadius.circular(10),
      ),
      width: Get.width,
      margin: const EdgeInsets.all(12),
      child: Column(
        children: [
          // Content
          TasheraContent(
            controller: controller,
            searchController: _searchController,
            height: Get.height * 0.6,
            width: Get.width,
          ),
        ],
      ),
    );
  }
}
