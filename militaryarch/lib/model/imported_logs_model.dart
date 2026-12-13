class ImportedLogsModel {
  final int? id;
  final String importDate;
  final int importedDataCount;
  final String importedFrom;
  final String importedTo;

  ImportedLogsModel({
    this.id,
    required this.importDate,
    required this.importedDataCount,
    required this.importedFrom,
    required this.importedTo,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'import_date': importDate,
        'imported_data_count': importedDataCount,
        'imported_from': importedFrom,
        'imported_to': importedTo,
      };

  static ImportedLogsModel fromMap(Map<String, dynamic> map) =>
      ImportedLogsModel(
        id: map['id'],
        importDate: map['import_date'],
        importedDataCount: map['imported_data_count'],
        importedFrom: map['imported_from'],
        importedTo: map['imported_to'],
      );
}
