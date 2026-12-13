import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/commander_settings_controller.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/switch_theme.dart';

class CommanderSettingsPage extends StatelessWidget {
  const CommanderSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<CommanderSettingsController>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final width = Get.width;
    final iconColor = isDark ? Colors.white : AppColor.primaryColor;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.settings, color: iconColor),
                  const SizedBox(width: 8),
                  Text(
                    'الإعدادات',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ],
              ),
              const SizedBox(height: 40),
              _buildSectionHeader(
                context,
                icon: Icons.palette_outlined,
                title: 'المظهر',
                iconColor: iconColor,
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: width * 0.45,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withOpacity(0.05)
                        : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark
                          ? Colors.white12
                          : AppColor.primaryColor.withOpacity(0.15),
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(
                        'تغيير الوضع :',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(width: 24),
                      const ThemeSwitcher(),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 32),
              _buildSectionHeader(
                context,
                icon: Icons.notifications_outlined,
                title: 'الإشعارات',
                iconColor: iconColor,
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: width * 0.45,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withOpacity(0.05)
                        : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark
                          ? Colors.white12
                          : AppColor.primaryColor.withOpacity(0.15),
                    ),
                  ),
                  child: Obx(
                    () {
                      final muted = controller.muteNotificationSound.value;
                      final soundOn = !muted;
                      final isLoading = controller.isMuteLoading.value;

                      return Row(
                        children: [
                          Text(
                            'صوت الإشعارات :',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(width: 24),
                          _buildSoundSwitcher(
                            isDark: isDark,
                            soundOn: soundOn,
                            isLoading: isLoading,
                            onToggleSound: (enabled) {
                              if (!isLoading) {
                                controller.setMuteNotificationSound(!enabled);
                              }
                            },
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSoundSwitcher({
    required bool isDark,
    required bool soundOn,
    required bool isLoading,
    required ValueChanged<bool> onToggleSound,
  }) {
    final isLight = !isDark;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isLight ? Colors.grey[200] : Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildSoundButton(
            isLight: isLight,
            label: 'تشغيل',
            icon: Icons.volume_up,
            isSelected: soundOn,
            onTap: () => onToggleSound(true),
          ),
          const SizedBox(width: 8),
          _buildSoundButton(
            isLight: isLight,
            label: 'كتم',
            icon: Icons.volume_off,
            isSelected: !soundOn,
            onTap: () => onToggleSound(false),
          ),
        ],
      ),
    );
  }

  Widget _buildSoundButton({
    required bool isLight,
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? (isLight ? Colors.white : AppColor.primaryColor)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected
                  ? (isLight ? AppColor.primaryColor : Colors.white)
                  : Colors.grey[600],
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected
                    ? (isLight ? AppColor.primaryColor : Colors.white)
                    : Colors.grey[600],
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Color iconColor,
  }) {
    return Row(
      children: [
        Icon(icon, color: iconColor, size: 22),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ],
    );
  }
}
