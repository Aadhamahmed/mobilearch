class UnitTamamPerson {
  const UnitTamamPerson({
    required this.personCode,
    required this.personName,
    required this.rank,
    required this.isPresent,
    required this.absenceType,
    required this.entryHour,
    required this.borrowStatus,
    required this.rankCatId,
  });

  final String personCode;
  final String personName;
  final String rank;
  final bool isPresent;
  final String absenceType;
  final String entryHour;
  final int borrowStatus;
  final int rankCatId;

  factory UnitTamamPerson.fromJson(Map<String, dynamic> json) {
    return UnitTamamPerson(
      personCode: _text(json['PersonCode']),
      personName: _text(json['PersonName']),
      rank: _text(json['Rank']),
      isPresent: json['IsPresent'] == true,
      absenceType: _text(json['AbsenceType']),
      entryHour: _text(json['EntryHour']),
      borrowStatus: _asInt(json['BorrowStatus']),
      rankCatId: _asInt(json['RankCatId']),
    );
  }

  Map<String, dynamic> toJson() => {
        'PersonCode': personCode,
        'PersonName': personName,
        'Rank': rank,
        'IsPresent': isPresent,
        'AbsenceType': absenceType,
        'EntryHour': entryHour,
        'BorrowStatus': borrowStatus,
        'RankCatId': rankCatId,
      };
}

class UnitTamam {
  const UnitTamam({
    required this.firmCode,
    required this.firmName,
    required this.totalWeight,
    required this.totalIn,
    required this.totalOut,
    required this.offWeight,
    required this.offIn,
    required this.offOut,
    required this.safWeight,
    required this.safIn,
    required this.safOut,
    required this.soliWeight,
    required this.soliIn,
    required this.soliOut,
    required this.offWeightDet,
    required this.offInDet,
    required this.offOutDet,
    required this.safWeightDet,
    required this.safInDet,
    required this.safOutDet,
    required this.soliWeightDet,
    required this.soliInDet,
    required this.soliOutDet,
    required this.totalWeightDet,
    required this.totalInDet,
    required this.totalOutDet,
  });

  final String firmCode;
  final String firmName;
  final int totalWeight;
  final int totalIn;
  final int totalOut;
  final int offWeight;
  final int offIn;
  final int offOut;
  final int safWeight;
  final int safIn;
  final int safOut;
  final int soliWeight;
  final int soliIn;
  final int soliOut;
  final List<UnitTamamPerson> offWeightDet;
  final List<UnitTamamPerson> offInDet;
  final List<UnitTamamPerson> offOutDet;
  final List<UnitTamamPerson> safWeightDet;
  final List<UnitTamamPerson> safInDet;
  final List<UnitTamamPerson> safOutDet;
  final List<UnitTamamPerson> soliWeightDet;
  final List<UnitTamamPerson> soliInDet;
  final List<UnitTamamPerson> soliOutDet;
  final List<UnitTamamPerson> totalWeightDet;
  final List<UnitTamamPerson> totalInDet;
  final List<UnitTamamPerson> totalOutDet;

  factory UnitTamam.fromJson(Map<String, dynamic> root) {
    final data = root['data'] is Map
        ? Map<String, dynamic>.from(root['data'] as Map)
        : root;

    List<UnitTamamPerson> people(String key) {
      final nested = _people(data[key]);
      if (nested.isNotEmpty) return nested;
      return _people(root[key]);
    }

    return UnitTamam(
      firmCode: _text(data['firm_code'] ?? data['firmCode']),
      firmName: _text(data['firm_name'] ?? data['firmName']),
      totalWeight: _asInt(data['totalWeight']),
      totalIn: _asInt(data['totalIn']),
      totalOut: _asInt(data['totalOut']),
      offWeight: _asInt(data['OffWeight'] ?? data['offWeight']),
      offIn: _asInt(data['OffIn'] ?? data['offIn']),
      offOut: _asInt(data['OffOut'] ?? data['offOut']),
      safWeight: _asInt(data['SafWeight'] ?? data['safWeight']),
      safIn: _asInt(data['SafIn'] ?? data['safIn']),
      safOut: _asInt(data['SafOut'] ?? data['safOut']),
      soliWeight: _asInt(data['SoliWeight'] ?? data['soliWeight']),
      soliIn: _asInt(data['SoliIn'] ?? data['soliIn']),
      soliOut: _asInt(data['SoliOut'] ?? data['soliOut']),
      offWeightDet: people('offWeightDet'),
      offInDet: people('offInDet'),
      offOutDet: people('offOutDet'),
      safWeightDet: people('safWeightDet'),
      safInDet: people('safInDet'),
      safOutDet: people('safOutDet'),
      soliWeightDet: people('soliWeightDet'),
      soliInDet: people('soliInDet'),
      soliOutDet: people('soliOutDet'),
      totalWeightDet: people('totalWeightDet'),
      totalInDet: people('totalInDet'),
      totalOutDet: people('totalOutDet'),
    );
  }

  Map<String, dynamic> toJson() => {
        'firmCode': firmCode,
        'firmName': firmName,
        'totalWeight': totalWeight,
        'totalIn': totalIn,
        'totalOut': totalOut,
        'offWeight': offWeight,
        'offIn': offIn,
        'offOut': offOut,
        'safWeight': safWeight,
        'safIn': safIn,
        'safOut': safOut,
        'soliWeight': soliWeight,
        'soliIn': soliIn,
        'soliOut': soliOut,
        'offWeightDet': [for (final person in offWeightDet) person.toJson()],
        'offInDet': [for (final person in offInDet) person.toJson()],
        'offOutDet': [for (final person in offOutDet) person.toJson()],
        'safWeightDet': [for (final person in safWeightDet) person.toJson()],
        'safInDet': [for (final person in safInDet) person.toJson()],
        'safOutDet': [for (final person in safOutDet) person.toJson()],
        'soliWeightDet': [for (final person in soliWeightDet) person.toJson()],
        'soliInDet': [for (final person in soliInDet) person.toJson()],
        'soliOutDet': [for (final person in soliOutDet) person.toJson()],
        'totalWeightDet': [
          for (final person in totalWeightDet) person.toJson()
        ],
        'totalInDet': [for (final person in totalInDet) person.toJson()],
        'totalOutDet': [for (final person in totalOutDet) person.toJson()],
      };
}

String _text(dynamic value) => value?.toString().trim() ?? '';

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

List<UnitTamamPerson> _people(dynamic value) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item is Map)
        UnitTamamPerson.fromJson(Map<String, dynamic>.from(item)),
  ];
}
