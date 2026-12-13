// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class DocumentDetailText extends StatelessWidget {
  const DocumentDetailText({
    super.key,
    required this.theme,
    required this.title,
    required this.content,
    required this.icon,
  });

  final ThemeData theme;
  final IconData icon;
  final String title;
  final String content;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        Icon(icon, color: AppColor.primaryColor),
        const SizedBox(width: 8),
        AutoSizeText(title, style: theme.textTheme.titleMedium),
        const SizedBox(width: 8),
        AutoSizeText(
          content,
          style: theme.textTheme.bodySmall!
              .copyWith(fontWeight: FontWeight.bold, fontSize: 16),
          overflow: TextOverflow.fade,
          softWrap: false,
          maxLines: 2,
        ),
      ],
    );
  }
}
