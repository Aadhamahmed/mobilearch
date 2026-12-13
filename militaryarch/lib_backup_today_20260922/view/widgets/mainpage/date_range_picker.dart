import 'package:flutter/material.dart';
import 'package:flutter_date_pickers/flutter_date_pickers.dart' as dp;
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class DateRangePicker extends StatefulWidget {
  const DateRangePicker({super.key});

  @override
  _DateRangePickerState createState() => _DateRangePickerState();
}

class _DateRangePickerState extends State<DateRangePicker> {
  final DateTime _firstDate = DateTime.now().subtract(const Duration(days: 365));
  final DateTime _lastDate = DateTime.now().add(const Duration(days: 365));

  dp.DatePeriod _selectedPeriod = dp.DatePeriod(DateTime.now(), DateTime.now());

  @override
  Widget build(BuildContext context) {
    final isDark =
        Theme.of(context).brightness == Brightness.dark || Get.isDarkMode;
    final cancelBg = isDark ? const Color(0xFF243B4D) : Colors.grey[300]!;
    final cancelText = isDark ? Colors.white70 : Colors.black87;

    return Theme(
      data: (isDark ? ThemeData.dark() : ThemeData.light()).copyWith(
        colorScheme: isDark
            ? const ColorScheme.dark(
                primary: AppColor.primaryColor,
                surface: Color(0xFF1E3A4A),
                onSurface: Colors.white,
              )
            : const ColorScheme.light(
                primary: AppColor.primaryColor,
                surface: Colors.white,
                onSurface: Colors.black87,
              ),
        iconTheme: IconThemeData(
          color: isDark ? Colors.white : Colors.black87,
        ),
      ),
      child: Localizations.override(
        context: context,
        locale: const Locale('ar'),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.max,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: dp.RangePicker(
                    selectedPeriod: _selectedPeriod,
                    onChanged: (dp.DatePeriod newPeriod) {
                      setState(() {
                        _selectedPeriod = newPeriod;
                      });
                    },
                    firstDate: _firstDate,
                    lastDate: _lastDate,
                    datePickerStyles: dp.DatePickerRangeStyles(
                      defaultDateTextStyle: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                        fontFamily: 'Cairo',
                        fontSize: 14,
                      ),
                      currentDateStyle: TextStyle(
                        color: isDark ? const Color(0xFF38BDF8) : AppColor.primaryColor,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Cairo',
                        fontSize: 14,
                      ),
                      dayHeaderStyle: dp.DayHeaderStyle(
                        textStyle: TextStyle(
                          color: isDark ? Colors.white70 : Colors.black54,
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      displayedPeriodTitle: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        fontFamily: 'Cairo',
                      ),
                      selectedDateStyle: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Cairo',
                        fontSize: 14,
                      ),
                      selectedPeriodMiddleTextStyle: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                        fontFamily: 'Cairo',
                        fontSize: 14,
                      ),
                      disabledDateStyle: TextStyle(
                        color: isDark ? Colors.white24 : Colors.grey.shade400,
                        fontFamily: 'Cairo',
                      ),
                      selectedPeriodStartDecoration: BoxDecoration(
                        color: AppColor.primaryColor,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      selectedPeriodLastDecoration: BoxDecoration(
                        color: AppColor.primaryColor,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      selectedPeriodMiddleDecoration: BoxDecoration(
                        color: AppColor.primaryColor.withOpacity(isDark ? 0.45 : 0.3),
                        shape: BoxShape.rectangle,
                      ),
                    ),
                    datePickerLayoutSettings: const dp.DatePickerLayoutSettings(
                      maxDayPickerRowCount: 6,
                      showPrevMonthEnd: true,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pop(_selectedPeriod);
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
                      'تأكيد',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                    },
                    style: ButtonStyle(
                      backgroundColor: WidgetStateProperty.all(cancelBg),
                      shape: WidgetStateProperty.all(
                        RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    child: Text(
                      'الغاء',
                      style: TextStyle(color: cancelText),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
    );
  }
}
