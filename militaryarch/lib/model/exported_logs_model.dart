class ExportedLogsModel {
  final int? id;
  final String exportDate;
  final int exportedDataCount;

  ExportedLogsModel({
    this.id,
    required this.exportDate,
    required this.exportedDataCount,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'export_date': exportDate,
        'exported_data_count': exportedDataCount,
      };

  static ExportedLogsModel fromMap(Map<String, dynamic> map) =>
      ExportedLogsModel(
        id: map['id'],
        exportDate: map['export_date'],
        exportedDataCount: map['exported_data_count'],
      );
}
