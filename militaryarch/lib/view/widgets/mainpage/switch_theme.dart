import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/theme_controller.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class ThemeSwitcher extends StatelessWidget {
  const ThemeSwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeController themeController = Get.find<ThemeController>();

    return Obx(() {
      final isLight = themeController.themeMode.value == ThemeMode.light;

      return Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: isLight?Colors.grey[200]:Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildModeButton(
              isLight:isLight,
              label: 'فاتح',
              icon: Icons.light_mode,
              isSelected: isLight,
              onTap: () => themeController.setLightMode(),
            ),
            const SizedBox(width: 8),
            _buildModeButton(
              isLight:isLight,
              label: 'داكن',
              icon: Icons.dark_mode,
              isSelected: !isLight,
              onTap: () => themeController.setDarkMode(),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildModeButton(
    
    {
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
    required bool isLight
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? isLight? Colors.white:AppColor.primaryColor : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: isSelected ?isLight?AppColor.primaryColor:Colors.white:Colors.grey[600]),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? isLight?AppColor.primaryColor:Colors.white : Colors.grey[600],
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
