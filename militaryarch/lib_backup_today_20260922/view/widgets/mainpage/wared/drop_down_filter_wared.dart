import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class DropDownFilterWared extends StatelessWidget {
  const DropDownFilterWared({
    super.key,
    required this.controller,
  });

  final InboxControllerWared controller; // Accept both Sader and Wared

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      String currentFilter = '';
      List<String> filterOptions = [];
      List<String> filterValues = [];
      final List<IconData> filterIcons = [
        Icons.list,
        Icons.account_tree,
        Icons.account_tree_outlined,
      ];
      final List<Color> filterColors = [
        Colors.blueGrey, // الكل
        AppColor.primaryColor, // منتظر التصديق
        AppColor.primaryColor, // تم التصديق
      ];

      currentFilter = controller.isDistributedFilter.value;
      filterOptions = ['الكل', 'تم التوزيع', 'لم يتم التوزيع'];
      filterValues = ['all', 'تم التوزيع', 'لم يتم التوزيع'];

      return Container(
        height: Get.height * 0.055,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.blue),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: currentFilter,
              icon: const Icon(Icons.arrow_drop_down, color: Colors.blue),
              dropdownColor: Colors.white,
              borderRadius: BorderRadius.circular(8),
              style: const TextStyle(
                color: Colors.blue,
                fontWeight: FontWeight.normal,
                fontSize: 16,
              ),
              alignment: Alignment.centerLeft,
              isExpanded: false,
              onChanged: (value) {
                if (value != null) {
                  controller.filterDocumentsByDistribution(value);
                }
              },
              selectedItemBuilder: (context) {
                return filterOptions.map((item) {
                  return Align(
                    child: Text(
                      item,
                      style: const TextStyle(
                        color: Colors.blue,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  );
                }).toList();
              },
              items: filterValues.asMap().entries.map((entry) {
                final index = entry.key;
                final value = entry.value;
                return DropdownMenuItem(
                  value: value,
                  child: Row(
                    children: [
                      Icon(
                        filterIcons[index],
                        color: filterColors[index],
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        filterOptions[index],
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      );
    });
  }
}
