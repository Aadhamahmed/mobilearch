import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

/// ويدجت هيكل التحميل التفاعلي (Shimmer Effect) لجدول المكاتبات
/// يُعرض مكان جدول المكاتبات أثناء تحميل البيانات في:
/// 1. الوارد حديثاً
/// 2. أرشيف الوارد
/// 3. الصادر حديثاً
/// 4. أرشيف الصادر
class DocumentTableShimmer extends StatelessWidget {
  final bool isSader;
  final int rowCount;

  const DocumentTableShimmer({
    super.key,
    this.isSader = false,
    this.rowCount = 9,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // ألوان الشيمر متناسقة مع ثيم التطبيق الداكن والفاتح
    final baseColor =
        isDark ? const Color(0xFF243B4D) : const Color(0xFFE2E8F0);
    final highlightColor =
        isDark ? const Color(0xFF3A5D7A) : const Color(0xFFF8FAFC);
    final tableBg = isDark ? const Color(0xFF162736) : Colors.white;
    final headerBg =
        isDark ? const Color(0xFF243B4D) : const Color(0xFFF7F8FA);
    final borderColor =
        isDark ? const Color(0xFF2A4559) : const Color(0xFFE2E8F0);
    final dividerColor = isDark
        ? const Color(0xFF243B4D).withValues(alpha: 0.5)
        : const Color(0xFFF1F5F9);

    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Container(
        decoration: BoxDecoration(
          color: tableBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            // ترويسة الجدول
            Container(
              height: 48,
              color: headerBg,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Shimmer.fromColors(
                baseColor: baseColor,
                highlightColor: highlightColor,
                direction: ShimmerDirection.rtl,
                period: const Duration(milliseconds: 1500),
                child: _buildHeaderRow(),
              ),
            ),
            Divider(height: 1, thickness: 1, color: borderColor),
            // صفوف المكاتبات
            Expanded(
              child: Shimmer.fromColors(
                baseColor: baseColor,
                highlightColor: highlightColor,
                direction: ShimmerDirection.rtl,
                period: const Duration(milliseconds: 1500),
                child: ListView.separated(
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  itemCount: rowCount,
                  separatorBuilder: (_, __) => Divider(
                    height: 1,
                    thickness: 1,
                    color: dividerColor,
                  ),
                  itemBuilder: (context, index) => _buildDataRow(index),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderRow() {
    if (isSader) {
      return Row(
        children: [
          _cell(
            width: 36,
            alignment: Alignment.center,
            child: const _ShimmerBox(width: 14, height: 14, radius: 3),
          ),

          Expanded(
            flex: 28,
            child: _cell(
              child: const _ShimmerBox(width: 60, height: 12, radius: 4),
            ),
          ),
          Expanded(
            flex: 10,
            child: _cell(
              alignment: Alignment.center,
              child: const _ShimmerBox(width: 50, height: 12, radius: 4),
            ),
          ),
          Expanded(
            flex: 18,
            child: _cell(
              child: const _ShimmerBox(width: 65, height: 12, radius: 4),
            ),
          ),
          Expanded(
            flex: 16,
            child: _cell(
              child: const _ShimmerBox(width: 60, height: 12, radius: 4),
            ),
          ),
          Expanded(
            flex: 14,
            child: _cell(
              alignment: Alignment.center,
              child: const _ShimmerBox(width: 45, height: 12, radius: 4),
            ),
          ),
          Expanded(
            flex: 14,
            child: _cell(
              alignment: Alignment.center,
              child: const _ShimmerBox(width: 45, height: 12, radius: 4),
            ),
          ),
          _cell(
            width: 32,
            alignment: Alignment.center,
            child: const _ShimmerBox(width: 16, height: 16, radius: 8),
          ),
        ],
      );
    }

    // وارد
    return Row(
      children: [
        _cell(
          width: 36,
          alignment: Alignment.center,
          child: const _ShimmerBox(width: 14, height: 14, radius: 3),
        ),

        Expanded(
          flex: 28,
          child: _cell(
            child: const _ShimmerBox(width: 60, height: 12, radius: 4),
          ),
        ),
        Expanded(
          flex: 8,
          child: _cell(
            alignment: Alignment.center,
            child: const _ShimmerBox(width: 45, height: 12, radius: 4),
          ),
        ),
        Expanded(
          flex: 10,
          child: _cell(
            alignment: Alignment.center,
            child: const _ShimmerBox(width: 50, height: 12, radius: 4),
          ),
        ),
        Expanded(
          flex: 10,
          child: _cell(
            alignment: Alignment.center,
            child: const _ShimmerBox(width: 55, height: 12, radius: 4),
          ),
        ),
        Expanded(
          flex: 18,
          child: _cell(
            child: const _ShimmerBox(width: 60, height: 12, radius: 4),
          ),
        ),
        Expanded(
          flex: 9,
          child: _cell(
            alignment: Alignment.center,
            child: const _ShimmerBox(width: 45, height: 12, radius: 4),
          ),
        ),
        Expanded(
          flex: 8,
          child: _cell(
            alignment: Alignment.center,
            child: const _ShimmerBox(width: 40, height: 12, radius: 4),
          ),
        ),
        Expanded(
          flex: 9,
          child: _cell(
            alignment: Alignment.center,
            child: const _ShimmerBox(width: 45, height: 12, radius: 4),
          ),
        ),
        _cell(
          width: 32,
          alignment: Alignment.center,
          child: const _ShimmerBox(width: 16, height: 16, radius: 8),
        ),
      ],
    );
  }

  Widget _buildDataRow(int index) {
    final secondLineFactor = (index % 3 == 0)
        ? 0.65
        : (index % 3 == 1 ? 0.85 : 0.45);

    if (isSader) {
      return Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            _cell(
              width: 36,
              alignment: Alignment.center,
              child: const _ShimmerBox(width: 20, height: 14, radius: 4),
            ),

            Expanded(
              flex: 28,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FractionallySizedBox(
                      widthFactor: 0.95,
                      child: _ShimmerBox(height: 12, radius: 4),
                    ),
                    const SizedBox(height: 6),
                    FractionallySizedBox(
                      widthFactor: secondLineFactor,
                      child: const _ShimmerBox(height: 10, radius: 4),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              flex: 10,
              child: _cell(
                alignment: Alignment.center,
                child: const _ShimmerBox(width: 65, height: 12, radius: 4),
              ),
            ),
            Expanded(
              flex: 18,
              child: _cell(
                child: _ShimmerBox(
                  width: (index % 2 == 0) ? 100 : 75,
                  height: 12,
                  radius: 4,
                ),
              ),
            ),
            Expanded(
              flex: 16,
              child: _cell(
                child: _ShimmerBox(
                  width: (index % 2 == 0) ? 90 : 65,
                  height: 12,
                  radius: 4,
                ),
              ),
            ),
            Expanded(
              flex: 14,
              child: _cell(
                alignment: Alignment.center,
                child: const _ShimmerBox(width: 55, height: 18, radius: 9),
              ),
            ),
            Expanded(
              flex: 14,
              child: _cell(
                alignment: Alignment.center,
                child: const _ShimmerBox(width: 50, height: 18, radius: 9),
              ),
            ),
            _cell(
              width: 32,
              alignment: Alignment.center,
              child: const _ShimmerBox(width: 18, height: 18, radius: 9),
            ),
          ],
        ),
      );
    }

    // وارد
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          _cell(
            width: 36,
            alignment: Alignment.center,
            child: const _ShimmerBox(width: 20, height: 14, radius: 4),
          ),

          Expanded(
            flex: 28,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FractionallySizedBox(
                    widthFactor: 0.95,
                    child: _ShimmerBox(height: 12, radius: 4),
                  ),
                  const SizedBox(height: 6),
                  FractionallySizedBox(
                    widthFactor: secondLineFactor,
                    child: const _ShimmerBox(height: 10, radius: 4),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            flex: 8,
            child: _cell(
              alignment: Alignment.center,
              child: const _ShimmerBox(width: 45, height: 12, radius: 4),
            ),
          ),
          Expanded(
            flex: 10,
            child: _cell(
              alignment: Alignment.center,
              child: const _ShimmerBox(width: 65, height: 12, radius: 4),
            ),
          ),
          Expanded(
            flex: 10,
            child: _cell(
              alignment: Alignment.center,
              child: const _ShimmerBox(width: 65, height: 12, radius: 4),
            ),
          ),
          Expanded(
            flex: 18,
            child: _cell(
              child: _ShimmerBox(
                width: (index % 2 == 0) ? 100 : 75,
                height: 12,
                radius: 4,
              ),
            ),
          ),
          Expanded(
            flex: 9,
            child: _cell(
              alignment: Alignment.center,
              child: const _ShimmerBox(width: 50, height: 18, radius: 9),
            ),
          ),
          Expanded(
            flex: 8,
            child: _cell(
              alignment: Alignment.center,
              child: const _ShimmerBox(width: 42, height: 18, radius: 9),
            ),
          ),
          Expanded(
            flex: 9,
            child: _cell(
              alignment: Alignment.center,
              child: const _ShimmerBox(width: 48, height: 18, radius: 9),
            ),
          ),
          _cell(
            width: 32,
            alignment: Alignment.center,
            child: const _ShimmerBox(width: 18, height: 18, radius: 9),
          ),
        ],
      ),
    );
  }

  Widget _cell({
    double? width,
    required Widget child,
    Alignment alignment = Alignment.centerRight,
    EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 4),
  }) {
    final content = Padding(
      padding: padding,
      child: Align(
        alignment: alignment,
        child: child,
      ),
    );

    if (width != null) {
      return SizedBox(width: width, child: content);
    }
    return content;
  }
}

class _ShimmerBox extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;

  const _ShimmerBox({
    this.width,
    required this.height,
    this.radius = 4,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
