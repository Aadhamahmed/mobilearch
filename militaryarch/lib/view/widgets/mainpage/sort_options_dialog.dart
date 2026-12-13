import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class SortOptionsDialog extends StatefulWidget {
  final String currentSortField;
  final String currentSortOrder;

  const SortOptionsDialog({
    super.key,
    required this.currentSortField,
    required this.currentSortOrder,
  });

  @override
  _SortOptionsDialogState createState() => _SortOptionsDialogState();
}

class _SortOptionsDialogState extends State<SortOptionsDialog> {
  late String _selectedField;
  late String _selectedOrder;

  @override
  void initState() {
    super.initState();
    _selectedField = widget.currentSortField;
    _selectedOrder = widget.currentSortOrder;
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'ترتيب المكاتبات',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),

            // Sort Field Selection
            const Text(
              'ترتيب حسب:',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: RadioListTile<String>(
                    title: const Text('تاريخ المكاتبة'),
                    value: 'documentDate',
                    groupValue: _selectedField,
                    onChanged: (value) {
                      setState(() {
                        _selectedField = value!;
                      });
                    },
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                Expanded(
                  child: RadioListTile<String>(
                    title: const Text('تاريخ آخر تعديل'),
                    value: 'lastModified',
                    groupValue: _selectedField,
                    onChanged: (value) {
                      setState(() {
                        _selectedField = value!;
                      });
                    },
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Sort Order Selection
            const Text(
              'نوع الترتيب:',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: RadioListTile<String>(
                    title: const Text('تصاعدي (الأقدم أولاً)'),
                    value: 'asc',
                    groupValue: _selectedOrder,
                    onChanged: (value) {
                      setState(() {
                        _selectedOrder = value!;
                      });
                    },
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                Expanded(
                  child: RadioListTile<String>(
                    title: const Text('تنازلي (الأحدث أولاً)'),
                    value: 'desc',
                    groupValue: _selectedOrder,
                    onChanged: (value) {
                      setState(() {
                        _selectedOrder = value!;
                      });
                    },
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Get.back(result: {
                        'field': _selectedField,
                        'order': _selectedOrder,
                      });
                    },
                    style: ButtonStyle(
                      backgroundColor:
                          WidgetStateProperty.all(AppColor.primaryColor),
                      shape: WidgetStateProperty.all(
                        RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    child: const Text(
                      'تطبيق',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Get.back(); // Cancel without result
                    },
                    style: ButtonStyle(
                      backgroundColor:
                          WidgetStateProperty.all(Colors.grey[300]),
                      shape: WidgetStateProperty.all(
                        RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    child: const Text(
                      'إلغاء',
                      style: TextStyle(color: Colors.black87),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
