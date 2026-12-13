import 'package:flutter/material.dart';

enum FilterOption { option1, option2, option3, option4 }

FilterOption selectedOption = FilterOption.option1;

class FilterRadioOption extends StatelessWidget {
  final String label;
  final FilterOption value;
  final FilterOption groupValue;
  final ValueChanged<FilterOption?> onChanged;

  const FilterRadioOption({
    super.key,
    required this.label,
    required this.value,
    required this.groupValue,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Radio<FilterOption>(
          value: value,
          groupValue: groupValue,
          onChanged: onChanged,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
