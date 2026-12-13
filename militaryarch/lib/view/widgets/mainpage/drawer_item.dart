import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool extended;
  final VoidCallback onTap;
  final bool selected;
  final Widget? trailing;
  final String? collapsedBadge;
  final bool? exit;
  final bool highlightPulse;
  const DrawerItem({
    super.key,
    required this.icon,
    required this.label,
    required this.extended,
    required this.onTap,
    required this.exit,
    this.selected = false,
    this.trailing,
    this.collapsedBadge,
    this.highlightPulse = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final showPulse = highlightPulse && !selected && !(exit ?? false);
    final unselectedIconColor = isDark ? Colors.white : AppColor.primaryColor;

    final iconColor = (exit ?? false)
        ? Colors.red
        : selected
            ? Colors.white
            : showPulse
                ? (isDark
                    ? const Color(0xFFFBBF24)
                    : const Color(0xFFD97706))
                : unselectedIconColor;

    final textColor = selected
        ? Colors.white
        : showPulse
            ? (isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E))
            : isDark
                ? Colors.white
                : AppColor.primaryColor;

    final collapsedBadgeColor = showPulse
        ? (isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706))
        : AppColor.secondaryColor;

    final content = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: extended ? 16 : 0,
            vertical: 8,
          ),
          child: extended
              ? Row(
                  children: [
                    Icon(icon, color: iconColor, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          color: textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (trailing != null) trailing!,
                  ],
                )
              : SizedBox(
                  height: 48,
                  child: Center(
                    child: collapsedBadge == null
                        ? Icon(icon, color: iconColor, size: 24)
                        : SizedBox(
                            width: 28,
                            height: 28,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Center(
                                  child: Icon(icon, color: iconColor, size: 24),
                                ),
                                PositionedDirectional(
                                  top: -5,
                                  end: -7,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4, vertical: 1),
                                    constraints: const BoxConstraints(
                                      minWidth: 17,
                                      minHeight: 17,
                                    ),
                                    decoration: BoxDecoration(
                                      color: collapsedBadgeColor,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: selected
                                            ? AppColor.primaryColor
                                            : (isDark
                                                ? const Color(0xFF002B46)
                                                : AppColor.thirdColor),
                                        width: 1.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: 0.2),
                                          blurRadius: 3,
                                          offset: const Offset(0, 1),
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      collapsedBadge!,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.bold,
                                        height: 1.1,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
        ),
      ),
    );

    if (showPulse) {
      return _PulsingDrawerHighlight(
        key: const Key('drawer_item_pulse_highlight'),
        isDark: isDark,
        child: content,
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: selected
          ? BoxDecoration(
              color: AppColor.primaryColor,
              borderRadius: BorderRadius.circular(12),
            )
          : null,
      child: content,
    );
  }
}

class _PulsingDrawerHighlight extends StatefulWidget {
  final bool isDark;
  final Widget child;

  const _PulsingDrawerHighlight({
    super.key,
    required this.isDark,
    required this.child,
  });

  @override
  State<_PulsingDrawerHighlight> createState() =>
      _PulsingDrawerHighlightState();
}

class _PulsingDrawerHighlightState extends State<_PulsingDrawerHighlight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1350),
    );
    _pulse = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutSine,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 0.6;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      child: widget.child,
      builder: (context, child) {
        final t = _pulse.value;
        final bgStart = widget.isDark
            ? Color.lerp(
                const Color(0xFF3A280A),
                const Color(0xFF5D3E0D),
                t,
              )!
            : Color.lerp(
                const Color(0xFFFFF8E1),
                const Color(0xFFFFE599),
                t,
              )!;
        final bgEnd = widget.isDark
            ? Color.lerp(
                const Color(0xFF281D09),
                const Color(0xFF47300C),
                t,
              )!
            : Color.lerp(
                const Color(0xFFFFF3CD),
                const Color(0xFFFFD86B),
                t,
              )!;
        final borderColor = const Color(0xFFF59E0B)
            .withValues(alpha: (widget.isDark ? 0.45 : 0.50) + (0.45 * t));
        final glowColor = const Color(0xFFF59E0B)
            .withValues(alpha: (widget.isDark ? 0.16 : 0.18) + (0.28 * t));

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [bgStart, bgEnd],
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: 1.4),
            boxShadow: [
              BoxShadow(
                color: glowColor,
                blurRadius: 8 + (6 * t),
                spreadRadius: 0.4 * t,
              ),
            ],
          ),
          child: child,
        );
      },
    );
  }
}
