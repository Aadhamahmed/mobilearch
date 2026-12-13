import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class TabLabel extends StatelessWidget {
  final String label;
  final bool isSelected;
  
  const TabLabel({
    super.key, 
    required this.label,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontSize: 17,
        color: isSelected ? AppColor.primaryColor : Colors.grey,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
      ),
    );
  }
}
