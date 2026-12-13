import 'package:flutter/material.dart';

class ArabicToggleTabs extends StatefulWidget {
  const ArabicToggleTabs({super.key});

  @override
  _ArabicToggleTabsState createState() => _ArabicToggleTabsState();
}

class _ArabicToggleTabsState extends State<ArabicToggleTabs> {
  bool isPrimarySelected = true;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl, // Important for Arabic layout
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => isPrimarySelected = true),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color:
                      isPrimarySelected ? const Color(0xFF003A63) : const Color(0xFFF5F7FB),
                  borderRadius: const BorderRadius.only(
                    topRight: Radius.circular(20),
                    bottomRight: Radius.circular(20),
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  'أساسي',
                  style: TextStyle(
                    color: isPrimarySelected ? Colors.white : Colors.black,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => isPrimarySelected = false),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: !isPrimarySelected
                      ? const Color(0xFF003A63)
                      : const Color(0xFFF5F7FB),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(20),
                    bottomLeft: Radius.circular(20),
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  'معلوماتية',
                  style: TextStyle(
                    color: !isPrimarySelected ? Colors.white : Colors.black,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
