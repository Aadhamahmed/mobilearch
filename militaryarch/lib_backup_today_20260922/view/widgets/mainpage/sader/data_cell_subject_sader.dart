import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/model/document_model._sader.dart';

class DataCellSubjectSader extends StatelessWidget {
  const DataCellSubjectSader({super.key, required this.row});

  final DocumentModelSader row;

  @override
  Widget build(BuildContext context) {
    final subject = row.documentSubject.trim().isEmpty
        ? 'غير مسجل'
        : row.documentSubject;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Tooltip(
          message: subject,
          preferBelow: false,
          waitDuration: const Duration(milliseconds: 350),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _subjectColor(subject),
              shape: BoxShape.rectangle,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              subject,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
              ),
            ),
          ),
        ),
      ],
    );
  }

  _subjectColor(String subject) {
    switch (subject) {
      case 'عام':
        return Colors.blue;
      case 'عاجل':
        return Colors.orange[500];
      case 'غير مسجل':
        return Colors.blue;
      default:
        return Colors.blue;
    }
  }
}
