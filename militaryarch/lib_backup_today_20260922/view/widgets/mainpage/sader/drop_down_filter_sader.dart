import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_sader.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared.dart';

class DropDownFilterSader extends StatelessWidget {
  const DropDownFilterSader({
    super.key,
    required this.controller,
  });

  final dynamic controller; // Accept both Sader and Wared

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final bool isSader = controller is InboxControllerSader;
      final bool isWared = controller is InboxControllerWared;

      String currentFilter = '';
      List<String> filterOptions = [];
      List<String> filterValues = [];
      final List<IconData> filterIcons = [
        Icons.list, // الكل
        Icons.hourglass_top_sharp, // منتظر التصديق
        Icons.done, // تم التصديق
        Icons.close_outlined,
        // لم يتم التصديق
      ];
      final List<Color> filterColors = [
        Colors.blueGrey, // الكل
        Colors.orange, // منتظر التصديق
        Colors.green, // تم التصديق
        Colors.red, // لم يتم التصديق
      ];

      currentFilter = controller.isConfirmedFilter.value;
      filterOptions = ['الكل', 'منتظر التصديق', 'تم التصديق', 'لم يتم التصديق'];
      filterValues = ['all', 'منتظر التصديق', 'تم التصديق', 'لم يتم التصديق'];
      // Ensure currentFilter is valid
      if (!filterValues.contains(currentFilter)) {
        currentFilter = filterValues.first;
        controller.isConfirmedFilter.value = currentFilter;
      }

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
                  controller.filterDocumentsByConfirmation(value);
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
