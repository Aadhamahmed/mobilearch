import 'dart:math' as math;

import 'package:flutter/material.dart';

/// قائمة أرقام تثبت على الزر نفسه.
/// قائمة [DropdownButton] العادية بتطلع فوق الشاشة لما الزر يكون في آخر الصفحة.
class AnchoredIntDropdown extends StatefulWidget {
  const AnchoredIntDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    required this.textColor,
    required this.menuColor,
  });

  final int value;
  final List<int> items;
  final ValueChanged<int> onChanged;
  final Color textColor;
  final Color menuColor;

  @override
  State<AnchoredIntDropdown> createState() => _AnchoredIntDropdownState();
}

class _AnchoredIntDropdownState extends State<AnchoredIntDropdown> {
  final _buttonKey = GlobalKey();
  OverlayEntry? _entry;

  @override
  void dispose() {
    _removeMenu();
    super.dispose();
  }

  void _removeMenu() {
    _entry?.remove();
    _entry = null;
  }

  void _open() {
    final buttonBox = _buttonKey.currentContext?.findRenderObject() as RenderBox?;
    if (buttonBox == null || !buttonBox.hasSize) return;
    final overlay = Overlay.of(context);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (overlayBox == null) return;

    final origin = buttonBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    final button = origin & buttonBox.size;
    const itemHeight = 40.0;
    final menuHeight = widget.items.length * itemHeight;
    final menuWidth = math.max(button.width, 72.0);
    final screen = overlayBox.size;
    const gap = 4.0;

    final spaceBelow = screen.height - button.bottom - gap;
    final top = spaceBelow >= menuHeight
        ? button.bottom + gap
        : math.max(gap, button.top - menuHeight - gap);
    var left = button.left;
    if (left + menuWidth > screen.width - gap) {
      left = screen.width - menuWidth - gap;
    }
    if (left < gap) left = gap;

    _removeMenu();
    _entry = OverlayEntry(
      builder: (overlayContext) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _removeMenu,
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: menuWidth,
              child: Material(
                color: widget.menuColor,
                surfaceTintColor: Colors.transparent,
                elevation: 8,
                borderRadius: BorderRadius.circular(8),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final item in widget.items)
                      InkWell(
                        onTap: () {
                          _removeMenu();
                          if (item != widget.value) widget.onChanged(item);
                        },
                        child: Container(
                          height: itemHeight,
                          alignment: Alignment.center,
                          color: item == widget.value
                              ? widget.textColor.withValues(alpha: 0.08)
                              : null,
                          child: Text(
                            '$item',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.bold,
                              color: widget.textColor,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
    overlay.insert(_entry!);
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: _buttonKey,
      onTap: _open,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${widget.value}',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
                color: widget.textColor,
              ),
            ),
            Icon(Icons.arrow_drop_down, color: widget.textColor),
          ],
        ),
      ),
    );
  }
}
