// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class DocumentDetailText extends StatelessWidget {
  const DocumentDetailText({
    super.key,
    required this.theme,
    required this.title,
    required this.content,
    required this.icon,
    this.wrapContent = false,
  });

  final ThemeData theme;
  final IconData icon;
  final String title;
  final String content;

  /// جملة طويلة تاخد باقي العرض وتلف على أكتر من سطر.
  final bool wrapContent;

  @override
  Widget build(BuildContext context) {
    final isDark = theme.brightness == Brightness.dark;
    final iconColor = isDark ? Colors.white : AppColor.primaryColor;
    final titleStyle = (theme.textTheme.titleMedium ??
            const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppColor.primaryColor,
            ))
        .copyWith(height: 1.35);
    final contentStyle = (theme.textTheme.bodySmall ??
            TextStyle(color: isDark ? Colors.white : Colors.black))
        .copyWith(
      fontWeight: FontWeight.bold,
      fontSize: 16,
      height: 1.35,
    );

    final labelSpan = Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: SizedBox(
                width: 24,
                height: 24,
                child: Center(
                  child: Icon(icon, size: 21, color: iconColor),
                ),
              ),
            ),
          ),
          TextSpan(
            text: title.trimRight(),
            style: titleStyle,
          ),
        ],
      ),
      textDirection: TextDirection.rtl,
      maxLines: 1,
      softWrap: false,
    );

    if (wrapContent) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          labelSpan,
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              content,
              style: contentStyle,
              softWrap: true,
            ),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final contentText = Text(
          content,
          style: contentStyle,
          overflow: TextOverflow.ellipsis,
          softWrap: false,
          maxLines: 1,
        );
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            labelSpan,
            const SizedBox(width: 8),
            if (constraints.hasBoundedWidth)
              Flexible(child: contentText)
            else
              contentText,
          ],
        );
      },
    );
  }
}
