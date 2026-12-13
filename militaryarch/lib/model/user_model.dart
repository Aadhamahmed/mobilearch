class UserModel {
  USERINFO? uSERINFO;
  UNITINFO? uNITINFO;
  List<BRANCHES>? bRANCHES;
  List<OFFICERS>? oFFICERS;
  List<TOPLEVELS>? tOPLEVELS;
  List<SIGNATURES>? sIGNATURES;
  List<TASHERAT>? tASHERAT;

  UserModel({
    this.uSERINFO,
    this.uNITINFO,
    this.bRANCHES,
    this.oFFICERS,
    this.tOPLEVELS,
    this.sIGNATURES,
    this.tASHERAT,
  });

  UserModel.fromJson(Map<String, dynamic> json) {
    uSERINFO =
        json['USERINFO'] != null ? USERINFO.fromJson(json['USERINFO']) : null;
    uNITINFO =
        json['UNITINFO'] != null ? UNITINFO.fromJson(json['UNITINFO']) : null;
    if (json['BRANCHES'] != null) {
      bRANCHES = <BRANCHES>[];
      json['BRANCHES'].forEach((v) => bRANCHES!.add(BRANCHES.fromJson(v)));
    }
    if (json['OFFICERS'] != null) {
      oFFICERS = <OFFICERS>[];
      json['OFFICERS'].forEach((v) => oFFICERS!.add(OFFICERS.fromJson(v)));
    }
    if (json['TOPLEVELS'] != null) {
      tOPLEVELS = <TOPLEVELS>[];
      json['TOPLEVELS'].forEach((v) => tOPLEVELS!.add(TOPLEVELS.fromJson(v)));
    }
    if (json['SIGNATURES'] != null) {
      sIGNATURES = <SIGNATURES>[];
      json['SIGNATURES'].forEach((v) => sIGNATURES!.add(SIGNATURES.fromJson(v)));
    }
    if (json['TASHERAT'] != null) {
      tASHERAT = <TASHERAT>[];
      json['TASHERAT'].forEach((v) => tASHERAT!.add(TASHERAT.fromJson(v)));
    }
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    if (uSERINFO != null) data['USERINFO'] = uSERINFO!.toJson();
    if (uNITINFO != null) data['UNITINFO'] = uNITINFO!.toJson();
    if (bRANCHES != null) data['BRANCHES'] = bRANCHES!.map((v) => v.toJson()).toList();
    if (oFFICERS != null) data['OFFICERS'] = oFFICERS!.map((v) => v.toJson()).toList();
    if (tOPLEVELS != null) data['TOPLEVELS'] = tOPLEVELS!.map((v) => v.toJson()).toList();
    if (sIGNATURES != null) data['SIGNATURES'] = sIGNATURES!.map((v) => v.toJson()).toList();
    if (tASHERAT != null) data['TASHERAT'] = tASHERAT!.map((v) => v.toJson()).toList();
    return data;
  }
}

// ─────────────────────────────────────────────
class USERINFO {
  String? nID;
  String? uSERNAME;
  bool? uSERACTIVATION;
  String? bRANCHNO;
  String? bRANCHNAME;
  String? jOBTYPENO;
  String? jOBNAME;
  String? rANKNO;
  String? rANKNAME;
  String? oFFNAME;
  String? mGRLEVEL;

  USERINFO({
    this.nID,
    this.uSERNAME,
    this.uSERACTIVATION,
    this.bRANCHNO,
    this.bRANCHNAME,
    this.jOBTYPENO,
    this.jOBNAME,
    this.rANKNO,
    this.rANKNAME,
    this.oFFNAME,
    this.mGRLEVEL,
  });

  USERINFO.fromJson(Map<String, dynamic> json) {
    nID = json['NID'];
    uSERNAME = json['USER_NAME'];
    uSERACTIVATION = json['USER_ACTIVATION'];
    bRANCHNO = json['BRANCH_NO'];
    bRANCHNAME = json['BRANCH_NAME'];
    jOBTYPENO = json['JOB_TYPE_NO'];
    jOBNAME = json['JOB_NAME'];
    rANKNO = json['RANK_NO'];
    rANKNAME = json['RANK_NAME'];
    oFFNAME = json['OFF_NAME'];
    mGRLEVEL = json['MGR_LEVEL'];
  }

  Map<String, dynamic> toJson() => {
        'NID': nID,
        'USER_NAME': uSERNAME,
        'USER_ACTIVATION': uSERACTIVATION,
        'BRANCH_NO': bRANCHNO,
        'BRANCH_NAME': bRANCHNAME,
        'JOB_TYPE_NO': jOBTYPENO,
        'JOB_NAME': jOBNAME,
        'RANK_NO': rANKNO,
        'RANK_NAME': rANKNAME,
        'OFF_NAME': oFFNAME,
        'MGR_LEVEL': mGRLEVEL,
      };
}

// ─────────────────────────────────────────────
class UNITINFO {
  String? hIAUNITCODE;
  String? cALCTNZUNITCODE;
  String? bRANCHNO;
  String? bRANCHNAME;

  UNITINFO({
    this.hIAUNITCODE,
    this.cALCTNZUNITCODE,
    this.bRANCHNO,
    this.bRANCHNAME,
  });

  UNITINFO.fromJson(Map<String, dynamic> json) {
    hIAUNITCODE = json['HIA_UNIT_CODE'];
    cALCTNZUNITCODE = json['CALC_TNZ_UNIT_CODE'];
    bRANCHNO = json['BRANCH_NO'];
    bRANCHNAME = json['BRANCH_NAME'];
  }

  Map<String, dynamic> toJson() => {
        'HIA_UNIT_CODE': hIAUNITCODE,
        'CALC_TNZ_UNIT_CODE': cALCTNZUNITCODE,
        'BRANCH_NO': bRANCHNO,
        'BRANCH_NAME': bRANCHNAME,
      };
}

// ─────────────────────────────────────────────
class BRANCHES {
  String? bRANCHNO;
  String? bRANCHNAME;
  String? cIVIDCARDNO;
  int? iSMAINBRANCH;

  BRANCHES({
    this.bRANCHNO,
    this.bRANCHNAME,
    this.cIVIDCARDNO,
    this.iSMAINBRANCH,
  });

  BRANCHES.fromJson(Map<String, dynamic> json) {
    bRANCHNO = json['BRANCH_NO'];
    bRANCHNAME = json['BRANCH_NAME'];
    cIVIDCARDNO = json['CIV_ID_CARD_NO'];
    iSMAINBRANCH = json['IS_MAIN_BRANCH'];
  }

  Map<String, dynamic> toJson() => {
        'BRANCH_NO': bRANCHNO,
        'BRANCH_NAME': bRANCHNAME,
        'CIV_ID_CARD_NO': cIVIDCARDNO,
        'IS_MAIN_BRANCH': iSMAINBRANCH,
      };
}

// ─────────────────────────────────────────────
class OFFICERS {
  String? nID;
  String? oFFNAME;
  String? rANKNO;
  String? rANKNAME;
  String? bRANCHNO;
  String? bRANCHNAME;
  String? iSCOMM;

  OFFICERS({
    this.nID,
    this.oFFNAME,
    this.rANKNO,
    this.rANKNAME,
    this.bRANCHNO,
    this.bRANCHNAME,
    this.iSCOMM,
  });

  OFFICERS.fromJson(Map<String, dynamic> json) {
    nID = json['NID'];
    oFFNAME = json['OFF_NAME'];
    rANKNO = json['RANK_NO'];
    rANKNAME = json['RANK_NAME'];
    bRANCHNO = json['BRANCH_NO'];
    bRANCHNAME = json['BRANCH_NAME'];
    iSCOMM = json['IS_COMM'];
  }

  Map<String, dynamic> toJson() => {
        'NID': nID,
        'OFF_NAME': oFFNAME,
        'RANK_NO': rANKNO,
        'RANK_NAME': rANKNAME,
        'BRANCH_NO': bRANCHNO,
        'BRANCH_NAME': bRANCHNAME,
        'IS_COMM': iSCOMM,
      };
}

// ─────────────────────────────────────────────
class TOPLEVELS {
  String? cIVIDCARDNO;
  String? oFFNAME;

  TOPLEVELS({this.cIVIDCARDNO, this.oFFNAME});

  TOPLEVELS.fromJson(Map<String, dynamic> json) {
    cIVIDCARDNO = json['CIV_ID_CARD_NO'];
    oFFNAME = json['OFF_NAME'];
  }

  Map<String, dynamic> toJson() => {
        'CIV_ID_CARD_NO': cIVIDCARDNO,
        'OFF_NAME': oFFNAME,
      };
}

// ─────────────────────────────────────────────
class SIGNATURES {
  String? sIGNATURENAME;
  int? sIGNATUREID;

  SIGNATURES({this.sIGNATURENAME, this.sIGNATUREID});

  SIGNATURES.fromJson(Map<String, dynamic> json) {
    sIGNATURENAME = json['SIGNATURE_NAME'];
    sIGNATUREID = json['SIGNATURE_ID'];
  }

  Map<String, dynamic> toJson() => {
        'SIGNATURE_NAME': sIGNATURENAME,
        'SIGNATURE_ID': sIGNATUREID,
      };
}

// ─────────────────────────────────────────────
class TASHERAT {
  String? tASHERATCODE;
  String? tASHERATNAME;

  TASHERAT({this.tASHERATCODE, this.tASHERATNAME});

  TASHERAT.fromJson(Map<String, dynamic> json) {
    tASHERATCODE = json['DCSN_STMT_CODE'];
    tASHERATNAME = json['DCSN_STMT_NAME'];
  }

  Map<String, dynamic> toJson() => {
        'DCSN_STMT_CODE': tASHERATCODE,
        'DCSN_STMT_NAME': tASHERATNAME,
      };
}
