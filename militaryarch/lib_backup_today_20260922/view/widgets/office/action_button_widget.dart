import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class ActionButtonWidget extends StatelessWidget {
  final VoidCallback onPressed;
  final String text;
  final IconData icon;
  final Color? backgroundColor;
  final Color? textColor;

  const ActionButtonWidget({
    super.key,
    required this.onPressed,
    required this.text,
    required this.icon,
    this.backgroundColor,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: backgroundColor ?? AppColor.primaryColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: textColor ?? Colors.white),
          const SizedBox(width: 8),
          Text(text,
              style: TextStyle(color: textColor ?? Colors.white, fontSize: 16)),
        ],
      ),
    );
  }
}
