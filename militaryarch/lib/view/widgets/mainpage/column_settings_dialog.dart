import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class ColumnSettingsDialog extends StatefulWidget {
  final Map<String, bool> currentColumnVisibility;
  final int maxColumns;

  const ColumnSettingsDialog({
    super.key,
    required this.currentColumnVisibility,
    this.maxColumns = 6,
  });

  @override
  _ColumnSettingsDialogState createState() => _ColumnSettingsDialogState();
}

class _ColumnSettingsDialogState extends State<ColumnSettingsDialog> {
  late Map<String, bool> _columnVisibility;
  late int _maxColumns;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _maxColumns = widget.maxColumns;
    _columnVisibility = Map.from(widget.currentColumnVisibility)
      ..remove('selection');
    _sanitizeVisibleCount();
  }

  void _sanitizeVisibleCount() {
    var visible =
        _columnVisibility.entries.where((e) => e.value).length;
    if (visible <= _maxColumns) return;

    var kept = 0;
    for (final key in _columnVisibility.keys.toList()) {
      if (_columnVisibility[key] != true) continue;
      if (kept < _maxColumns) {
        kept++;
        continue;
      }
      _columnVisibility[key] = false;
    }
  }

  void _toggleColumn(String columnName) {
    setState(() {
      _errorMessage = null;

      final visibleCount =
          _columnVisibility.values.where((visible) => visible).length;

      if (_columnVisibility[columnName] == true) {
        _columnVisibility[columnName] = false;
      } else if (visibleCount < _maxColumns) {
        _columnVisibility[columnName] = true;
      } else {
        _errorMessage = 'يمكن عرض $_maxColumns أعمدة كحد أقصى';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final visibleCount =
        _columnVisibility.values.where((visible) => visible).length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'إعدادات أعمدة البيانات',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '$visibleCount/$_maxColumns',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppColor.primaryColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ..._buildColumnRows(),
                    if (_errorMessage != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(top: 8, bottom: 4),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.withOpacity(0.3)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.error_outline,
                                color: Colors.red[700], size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.red[700],
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Get.back(result: _columnVisibility);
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
                    onPressed: () => Get.back(),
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

  List<Widget> _buildColumnRows() {
    final rows = <Widget>[];
    final columnKeys = _columnVisibility.keys.toList();

    for (var i = 0; i < columnKeys.length; i += 2) {
      final firstColumn = columnKeys[i];
      final secondColumn =
          (i + 1 < columnKeys.length) ? columnKeys[i + 1] : null;

      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _buildColumnToggle(firstColumn)),
            if (secondColumn != null)
              Expanded(child: _buildColumnToggle(secondColumn)),
          ],
        ),
      );

      if (i + 2 < columnKeys.length) {
        rows.add(const SizedBox(height: 4));
      }
    }

    return rows;
  }

  /// صف قابل للضغط بالإصبع والقلم — أفضل من CheckboxListTile على بعض أجهزة Samsung.
  Widget _buildColumnToggle(String columnKey) {
    final checked = _columnVisibility[columnKey] ?? false;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _toggleColumn(columnKey),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            children: [
              Checkbox(
                value: checked,
                activeColor: AppColor.primaryColor,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                onChanged: (_) => _toggleColumn(columnKey),
              ),
              Expanded(
                child: Text(
                  _getColumnDisplayName(columnKey),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _getColumnDisplayName(String columnKey) {
    switch (columnKey) {
      case 'number':
        return 'الرقم';
      case 'subject':
        return 'الشأن';
      case 'documentDate':
        return 'تاريخ التوزيع';
      case 'lastModified':
        return 'تاريخ آخر تعديل';
      case 'fromDep':
        return 'الجهة';
      case 'topic':
        return 'الموضوع';
      case 'distribution':
        return 'التوزيع';
      case 'fromDistDep':
        return 'الفرع المختص';
      case 'security':
        return 'السرية';
      case 'docInNo':
        return 'رقم الارشيف';
      case 'selection':
        return 'حذف المكاتبات';
      default:
        return columnKey;
    }
  }
}
