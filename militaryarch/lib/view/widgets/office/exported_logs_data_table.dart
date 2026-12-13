import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/model/exported_logs_model.dart';

class ExportedLogsDataTable extends StatelessWidget {
  final List<ExportedLogsModel> logs;
  final int currentPage;
  final int rowsPerPage;
  final List<bool> selected;
  final Function(int, bool) onSelectionChanged;

  const ExportedLogsDataTable({
    super.key,
    required this.logs,
    required this.currentPage,
    required this.rowsPerPage,
    required this.selected,
    required this.onSelectionChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.grey[50],
      ),
      child: SingleChildScrollView(
        child: DataTable(
          columnSpacing: 24,
          headingRowColor: WidgetStateProperty.all(const Color(0xFFF7F8FA)),
          dataRowHeight: 60,
          headingTextStyle: TextStyle(
            color: Colors.grey[800],
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
          showCheckboxColumn: false,
          columns: const [
            DataColumn(label: Text("#")),
            DataColumn(label: Text("تاريخ التصدير")),
            DataColumn(label: Text("عدد الوثائق")),
          ],
          rows: List<DataRow>.generate(
            logs.length,
            (index) {
              final log = logs[index];
              return DataRow(
                color: WidgetStateProperty.all(Colors.transparent),
                selected: index < selected.length ? selected[index] : false,
                onSelectChanged: (v) {
                  onSelectionChanged(index, v ?? false);
                },
                cells: [
                  DataCell(Text(
                    (index + 1 + currentPage * rowsPerPage).toString(),
                  )),
                  DataCell(Text(
                    "( ${log.exportDate.split(" ")[1].split(":")[0]}:${log.exportDate.split(" ")[1].split(":")[1]} )  ${log.exportDate.split(" ")[0]}  ",
                  )),
                  DataCell(Text(log.exportedDataCount.toString())),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
