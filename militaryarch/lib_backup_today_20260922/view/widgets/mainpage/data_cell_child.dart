import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/model/document_model.dart';

class DataCellChild extends StatelessWidget {
  const DataCellChild({super.key, required this.row, required this.security});

  final DocumentModel row;
  final bool security;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
                color: _securityColor(
                    security ? row.security : row.subject ?? 'عام'),
                shape: BoxShape.rectangle,
                borderRadius: BorderRadius.circular(16)),
            child: Text(
              security ? row.security : row.subject ?? 'عام',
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
