import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/model/document_model._sader.dart';

class DataCellSecuritySader extends StatelessWidget {
  const DataCellSecuritySader({super.key, required this.row});

  final DocumentModelSader row;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
                color: _securityColor(row.security),
                shape: BoxShape.rectangle,
                borderRadius: BorderRadius.circular(16)),
            child: Text(
              row.security == "غير مسجل" ? "بدون" : row.security,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
              ),
            )),
      ],
    );
  }

  _securityColor(String security) {
    switch (security) {
      case 'عاجل':
        return Colors.red;
      case 'سري':
        return Colors.orange[500];
      case 'عادي':
        return Colors.green;
      default:
        return Colors.blue;
    }
  }
}
