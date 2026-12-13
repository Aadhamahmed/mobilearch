// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/model/officer_model.dart';

class PrimaryTab extends StatelessWidget {
  const PrimaryTab({
    super.key,
    required this.currentOfficer,
    required this.controller,
  });

  final OfficerModel currentOfficer;
  final DocumentDetailsControllerWared controller;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        // النائب لا يستطيع تعديل توزيعات المدير
        bool isFromManager = (currentOfficer.isFromManager == "1" ||
            currentOfficer.isFromManager == "1.0");
        bool isDeputy = controller.managerLevel.value == "2";

        if (isDeputy && isFromManager) {
          // النائب يحاول تعديل توزيعة من المدير → منع
          return;
        }

        if (currentOfficer.isSelected && currentOfficer.distributionType != 1) {
          // Use the new synchronized method
          controller.updateDistributionType(currentOfficer, 1);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        decoration: BoxDecoration(
          color: () {
            bool isFromManager = (currentOfficer.isFromManager == "1" ||
                currentOfficer.isFromManager == "1.0");
            bool isDeputy = controller.managerLevel.value == "2";

            // إذا النائب فاتح توزيعة من المدير → أحمر
            if (isDeputy &&
                isFromManager &&
                currentOfficer.distributionType == 1) {
              return Colors.red;
            }

            // اللون الطبيعي
            return currentOfficer.isSelected &&
                    currentOfficer.distributionType == 1
                ? const Color(0xFF195A8C)
                : Colors.white;
          }(),
          borderRadius:
              const BorderRadius.horizontal(right: Radius.circular(20)),
          border: Border.all(
            color: Colors.grey.shade300,
            width: 1,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          "أساسي",
          style: TextStyle(
            color: currentOfficer.isSelected &&
                    currentOfficer.distributionType == 1
                ? Colors.white
                : Colors.grey.shade600,
            fontSize: 12,
            fontWeight: currentOfficer.isSelected &&
                    currentOfficer.distributionType == 1
                ? FontWeight.bold
                : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
