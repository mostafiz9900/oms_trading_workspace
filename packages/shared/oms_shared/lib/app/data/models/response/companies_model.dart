// To parse this JSON data, do
//
//     final companiesModel = companiesModelFromJson(jsonString);

import 'dart:convert';

CompaniesModel companiesModelFromJson(String str) =>
    CompaniesModel.fromJson(json.decode(str));

String companiesModelToJson(CompaniesModel data) => json.encode(data.toJson());

String? _stringField(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is String) return value;
  return value.toString();
}

Map<String, dynamic>? _mapField(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

int? _intField(Map<String, dynamic> json, String key, String modelField) {
  final value = json[key];
  if (value == null) return null;
  if (value is int) return value;
  if (value is double && value.isFinite) {
    return value.round();
  }
  if (value is String) {
    final clean = value.trim().replaceAll(',', '');
    if (clean.isEmpty) return null;
    final parsedInt = int.tryParse(clean);
    if (parsedInt != null) return parsedInt;
    final parsedDouble = double.tryParse(clean);
    if (parsedDouble != null && parsedDouble.isFinite) {
      return parsedDouble.round();
    }
    return null;
  }
  return null;
}

double? _doubleField(Map<String, dynamic> json, String key, String modelField) {
  final value = json[key];
  if (value == null) return null;
  if (value is num) return value.isFinite ? value.toDouble() : null;
  if (value is String) {
    final clean = value.trim().replaceAll(',', '').replaceAll('%', '');
    if (clean.isEmpty) return null;
    final parsed = double.tryParse(clean);
    return (parsed != null && parsed.isFinite) ? parsed : null;
  }
  return null;
}

Map<String, double?>? _growthField(Map<String, dynamic> json) {
  final value = json['growth'];
  if (value is! Map) return null;

  final result = <String, double?>{};
  value.forEach((key, item) {
    final stringKey = key?.toString();
    if (stringKey == null) return;
    if (item == null) {
      result[stringKey] = null;
    } else if (item is num) {
      result[stringKey] = item.isFinite ? item.toDouble() : null;
    } else if (item is String) {
      final clean = item.trim().replaceAll(',', '').replaceAll('%', '');
      final parsed = clean.isEmpty ? null : double.tryParse(clean);
      result[stringKey] = (parsed != null && parsed.isFinite) ? parsed : null;
    } else {
      result[stringKey] = null;
    }
  });
  return result;
}

class CompaniesModel {
  final String? companyName;
  final Fundamentals? fundamentals;
  final Map<String, double?>? growth;
  final ShareHolding? shareHolding;
  final String? symbol;

  CompaniesModel({
    this.companyName,
    this.fundamentals,
    this.growth,
    this.shareHolding,
    this.symbol,
  });

  CompaniesModel copyWith({
    String? companyName,
    Fundamentals? fundamentals,
    Map<String, double?>? growth,
    ShareHolding? shareHolding,
    String? symbol,
  }) => CompaniesModel(
    companyName: companyName ?? this.companyName,
    fundamentals: fundamentals ?? this.fundamentals,
    growth: growth ?? this.growth,
    shareHolding: shareHolding ?? this.shareHolding,
    symbol: symbol ?? this.symbol,
  );

  factory CompaniesModel.fromJson(Map<String, dynamic> json) {
    final fundamentalsMap = _mapField(json, "fundamentals");
    final shareHoldingMap = _mapField(json, "share_holding");
    return CompaniesModel(
      companyName: _stringField(json, "company_name"),
      fundamentals: fundamentalsMap == null
          ? null
          : Fundamentals.fromJson(fundamentalsMap),
      growth: _growthField(json),
      shareHolding: shareHoldingMap == null
          ? null
          : ShareHolding.fromJson(shareHoldingMap),
      symbol: _stringField(json, "symbol"),
    );
  }

  Map<String, dynamic> toJson() => {
    "company_name": companyName,
    "fundamentals": fundamentals?.toJson(),
    "growth": growth?.map(
      (key, value) => MapEntry<String, dynamic>(key, value),
    ),
    "share_holding": shareHolding?.toJson(),
    "symbol": symbol,
  };
}

class Fundamentals {
  final int? annYear;
  final int? authCap;
  final double? cashDividend;
  final String? category;
  final int? divYear;
  final double? divYield;
  final double? dividend;
  final Eps? eps;
  final double? epsTtm;
  final int? epsYear;
  final int? faceValue;
  final String? lastAgm;
  final double? marketCap;
  final double? nav;
  final Eps? nocfps;
  final int? nocfpsYear;
  final double? paidUpCap;
  final double? peAudited;
  final double? peTrailing;
  final double? peTtm;
  final int? q1Year;
  final int? q2Year;
  final int? q3Year;
  final String? recordDate;
  final String? sector;
  final double? stockDividend;
  final double? ttlShare;
  final Years? years;
  final String? yrEnd;

  Fundamentals({
    this.annYear,
    this.authCap,
    this.cashDividend,
    this.category,
    this.divYear,
    this.divYield,
    this.dividend,
    this.eps,
    this.epsTtm,
    this.epsYear,
    this.faceValue,
    this.lastAgm,
    this.marketCap,
    this.nav,
    this.nocfps,
    this.nocfpsYear,
    this.paidUpCap,
    this.peAudited,
    this.peTrailing,
    this.peTtm,
    this.q1Year,
    this.q2Year,
    this.q3Year,
    this.recordDate,
    this.sector,
    this.stockDividend,
    this.ttlShare,
    this.years,
    this.yrEnd,
  });

  Fundamentals copyWith({
    int? annYear,
    int? authCap,
    double? cashDividend,
    String? category,
    int? divYear,
    double? divYield,
    double? dividend,
    Eps? eps,
    double? epsTtm,
    int? epsYear,
    int? faceValue,
    String? lastAgm,
    double? marketCap,
    double? nav,
    Eps? nocfps,
    int? nocfpsYear,
    double? paidUpCap,
    double? peAudited,
    double? peTrailing,
    double? peTtm,
    int? q1Year,
    int? q2Year,
    int? q3Year,
    String? recordDate,
    String? sector,
    double? stockDividend,
    double? ttlShare,
    Years? years,
    String? yrEnd,
  }) => Fundamentals(
    annYear: annYear ?? this.annYear,
    authCap: authCap ?? this.authCap,
    cashDividend: cashDividend ?? this.cashDividend,
    category: category ?? this.category,
    divYear: divYear ?? this.divYear,
    divYield: divYield ?? this.divYield,
    dividend: dividend ?? this.dividend,
    eps: eps ?? this.eps,
    epsTtm: epsTtm ?? this.epsTtm,
    epsYear: epsYear ?? this.epsYear,
    faceValue: faceValue ?? this.faceValue,
    lastAgm: lastAgm ?? this.lastAgm,
    marketCap: marketCap ?? this.marketCap,
    nav: nav ?? this.nav,
    nocfps: nocfps ?? this.nocfps,
    nocfpsYear: nocfpsYear ?? this.nocfpsYear,
    paidUpCap: paidUpCap ?? this.paidUpCap,
    peAudited: peAudited ?? this.peAudited,
    peTrailing: peTrailing ?? this.peTrailing,
    peTtm: peTtm ?? this.peTtm,
    q1Year: q1Year ?? this.q1Year,
    q2Year: q2Year ?? this.q2Year,
    q3Year: q3Year ?? this.q3Year,
    recordDate: recordDate ?? this.recordDate,
    sector: sector ?? this.sector,
    stockDividend: stockDividend ?? this.stockDividend,
    ttlShare: ttlShare ?? this.ttlShare,
    years: years ?? this.years,
    yrEnd: yrEnd ?? this.yrEnd,
  );

  factory Fundamentals.fromJson(Map<String, dynamic> json) {
    final epsMap = _mapField(json, "eps");
    final nocfpsMap = _mapField(json, "nocfps");
    final yearsMap = _mapField(json, "years");
    return Fundamentals(
      annYear: _intField(json, "ann_year", "fundamentals.annYear"),
      authCap: _intField(json, "auth_cap", "fundamentals.authCap"),
      cashDividend: _doubleField(
        json,
        "cash_dividend",
        "fundamentals.cashDividend",
      ),
      category: _stringField(json, "category"),
      divYear: _intField(json, "div_year", "fundamentals.divYear"),
      divYield: _doubleField(json, "div_yield", "fundamentals.divYield"),
      dividend: _doubleField(json, "dividend", "fundamentals.dividend"),
      eps: epsMap == null ? null : Eps.fromJson(epsMap),
      epsTtm: _doubleField(json, "eps_ttm", "fundamentals.epsTtm"),
      epsYear: _intField(json, "eps_year", "fundamentals.epsYear"),
      faceValue: _intField(json, "face_value", "fundamentals.faceValue"),
      lastAgm: _stringField(json, "last_agm"),
      marketCap: _doubleField(json, "market_cap", "fundamentals.marketCap"),
      nav: _doubleField(json, "nav", "fundamentals.nav"),
      nocfps: nocfpsMap == null ? null : Eps.fromJson(nocfpsMap),
      nocfpsYear: _intField(json, "nocfps_year", "fundamentals.nocfpsYear"),
      paidUpCap: _doubleField(json, "paid_up_cap", "fundamentals.paidUpCap"),
      peAudited: _doubleField(json, "pe_audited", "fundamentals.peAudited"),
      peTrailing: _doubleField(json, "pe_trailing", "fundamentals.peTrailing"),
      peTtm: _doubleField(json, "pe_ttm", "fundamentals.peTtm"),
      q1Year: _intField(json, "q1_year", "fundamentals.q1Year"),
      q2Year: _intField(json, "q2_year", "fundamentals.q2Year"),
      q3Year: _intField(json, "q3_year", "fundamentals.q3Year"),
      recordDate: _stringField(json, "record_date"),
      sector: _stringField(json, "sector"),
      stockDividend: _doubleField(
        json,
        "stock_dividend",
        "fundamentals.stockDividend",
      ),
      ttlShare: _doubleField(json, "ttl_share", "fundamentals.ttlShare"),
      years: yearsMap == null ? null : Years.fromJson(yearsMap),
      yrEnd: _stringField(json, "yr_end"),
    );
  }

  Map<String, dynamic> toJson() => {
    "ann_year": annYear,
    "auth_cap": authCap,
    "cash_dividend": cashDividend,
    "category": category,
    "div_year": divYear,
    "div_yield": divYield,
    "dividend": dividend,
    "eps": eps?.toJson(),
    "eps_ttm": epsTtm,
    "eps_year": epsYear,
    "face_value": faceValue,
    "last_agm":
        lastAgm, // Store as string; parsing to DateTime is handled in fromJson
    "market_cap": marketCap,
    "nav": nav,
    "nocfps": nocfps?.toJson(),
    "nocfps_year": nocfpsYear,
    "paid_up_cap": paidUpCap,
    "pe_audited": peAudited,
    "pe_trailing": peTrailing,
    "pe_ttm": peTtm,
    "q1_year": q1Year,
    "q2_year": q2Year,
    "q3_year": q3Year,
    "record_date": recordDate,
    "sector": sector,
    "stock_dividend": stockDividend,
    "ttl_share": ttlShare,
    "years": years?.toJson(),
    "yr_end": yrEnd,
  };
}

class Eps {
  final double? ann;
  final int? annYear;
  final Details? details;
  final double? q1;
  final int? q1Year;
  final double? q2;
  final int? q2Year;
  final double? q3;
  final int? q3Year;

  Eps({
    this.ann,
    this.annYear,
    this.details,
    this.q1,
    this.q1Year,
    this.q2,
    this.q2Year,
    this.q3,
    this.q3Year,
  });

  Eps copyWith({
    double? ann,
    int? annYear,
    Details? details,
    double? q1,
    int? q1Year,
    double? q2,
    int? q2Year,
    double? q3,
    int? q3Year,
  }) => Eps(
    ann: ann ?? this.ann,
    annYear: annYear ?? this.annYear,
    details: details ?? this.details,
    q1: q1 ?? this.q1,
    q1Year: q1Year ?? this.q1Year,
    q2: q2 ?? this.q2,
    q2Year: q2Year ?? this.q2Year,
    q3: q3 ?? this.q3,
    q3Year: q3Year ?? this.q3Year,
  );

  factory Eps.fromJson(Map<String, dynamic> json) {
    final detailsMap = _mapField(json, "details");
    return Eps(
      ann: _doubleField(json, "ann", "fundamentals.eps.ann"),
      annYear: _intField(json, "ann_year", "fundamentals.eps.annYear"),
      details: detailsMap == null ? null : Details.fromJson(detailsMap),
      q1: _doubleField(json, "q1", "fundamentals.eps.q1"),
      q1Year: _intField(json, "q1_year", "fundamentals.eps.q1Year"),
      q2: _doubleField(json, "q2", "fundamentals.eps.q2"),
      q2Year: _intField(json, "q2_year", "fundamentals.eps.q2Year"),
      q3: _doubleField(json, "q3", "fundamentals.eps.q3"),
      q3Year: _intField(json, "q3_year", "fundamentals.eps.q3Year"),
    );
  }

  Map<String, dynamic> toJson() => {
    "ann": ann,
    "ann_year": annYear,
    "details": details?.toJson(),
    "q1": q1,
    "q1_year": q1Year,
    "q2": q2,
    "q2_year": q2Year,
    "q3": q3,
    "q3_year": q3Year,
  };
}

class Details {
  final Ann? ann;
  final Ann? q1;
  final Ann? q2;
  final Ann? q3;

  Details({this.ann, this.q1, this.q2, this.q3});

  Details copyWith({Ann? ann, Ann? q1, Ann? q2, Ann? q3}) => Details(
    ann: ann ?? this.ann,
    q1: q1 ?? this.q1,
    q2: q2 ?? this.q2,
    q3: q3 ?? this.q3,
  );

  factory Details.fromJson(Map<String, dynamic> json) {
    final annMap = _mapField(json, "ann");
    final q1Map = _mapField(json, "q1");
    final q2Map = _mapField(json, "q2");
    final q3Map = _mapField(json, "q3");
    return Details(
      ann: annMap == null ? null : Ann.fromJson(annMap),
      q1: q1Map == null ? null : Ann.fromJson(q1Map),
      q2: q2Map == null ? null : Ann.fromJson(q2Map),
      q3: q3Map == null ? null : Ann.fromJson(q3Map),
    );
  }

  Map<String, dynamic> toJson() => {
    "ann": ann?.toJson(),
    "q1": q1?.toJson(),
    "q2": q2?.toJson(),
    "q3": q3?.toJson(),
  };
}

class Ann {
  final double? diff;
  final double? val;
  final int? year;

  Ann({this.diff, this.val, this.year});

  Ann copyWith({double? diff, double? val, int? year}) => Ann(
    diff: diff ?? this.diff,
    val: val ?? this.val,
    year: year ?? this.year,
  );

  factory Ann.fromJson(Map<String, dynamic> json) => Ann(
    diff: _doubleField(json, "diff", "fundamentals.eps.details.diff"),
    val: _doubleField(json, "val", "fundamentals.eps.details.val"),
    year: _intField(json, "year", "fundamentals.eps.details.year"),
  );

  Map<String, dynamic> toJson() => {"diff": diff, "val": val, "year": year};
}

class Years {
  final int? ann;
  final int? dividend;
  final int? nocfpsAnn;
  final int? q1;
  final int? q2;
  final int? q3;

  Years({this.ann, this.dividend, this.nocfpsAnn, this.q1, this.q2, this.q3});

  Years copyWith({
    int? ann,
    int? dividend,
    int? nocfpsAnn,
    int? q1,
    int? q2,
    int? q3,
  }) => Years(
    ann: ann ?? this.ann,
    dividend: dividend ?? this.dividend,
    nocfpsAnn: nocfpsAnn ?? this.nocfpsAnn,
    q1: q1 ?? this.q1,
    q2: q2 ?? this.q2,
    q3: q3 ?? this.q3,
  );

  factory Years.fromJson(Map<String, dynamic> json) => Years(
    ann: _intField(json, "ann", "fundamentals.years.ann"),
    dividend: _intField(json, "dividend", "fundamentals.years.dividend"),
    nocfpsAnn: _intField(json, "nocfps_ann", "fundamentals.years.nocfpsAnn"),
    q1: _intField(json, "q1", "fundamentals.years.q1"),
    q2: _intField(json, "q2", "fundamentals.years.q2"),
    q3: _intField(json, "q3", "fundamentals.years.q3"),
  );

  Map<String, dynamic> toJson() => {
    "ann": ann,
    "dividend": dividend,
    "nocfps_ann": nocfpsAnn,
    "q1": q1,
    "q2": q2,
    "q3": q3,
  };
}

class ShareHolding {
  final String? asOnDate;
  final Changes? changes;
  final double? director;
  final double? foreign;
  final double? govt;
  final double? institute;
  final double? public;
  final Changes? sharesCount;
  final Changes? sharesCr;

  ShareHolding({
    this.asOnDate,
    this.changes,
    this.director,
    this.foreign,
    this.govt,
    this.institute,
    this.public,
    this.sharesCount,
    this.sharesCr,
  });

  ShareHolding copyWith({
    String? asOnDate,
    Changes? changes,
    double? director,
    double? foreign,
    double? govt,
    double? institute,
    double? public,
    Changes? sharesCount,
    Changes? sharesCr,
  }) => ShareHolding(
    asOnDate: asOnDate ?? this.asOnDate,
    changes: changes ?? this.changes,
    director: director ?? this.director,
    foreign: foreign ?? this.foreign,
    govt: govt ?? this.govt,
    institute: institute ?? this.institute,
    public: public ?? this.public,
    sharesCount: sharesCount ?? this.sharesCount,
    sharesCr: sharesCr ?? this.sharesCr,
  );

  factory ShareHolding.fromJson(Map<String, dynamic> json) {
    final changesMap = _mapField(json, "changes");
    final sharesCountMap = _mapField(json, "shares_count");
    final sharesCrMap = _mapField(json, "shares_cr");
    return ShareHolding(
      asOnDate: _stringField(json, "as_on_date"),
      changes: changesMap == null ? null : Changes.fromJson(changesMap),
      director: _doubleField(json, "director", "shareHolding.director"),
      foreign: _doubleField(json, "foreign", "shareHolding.foreign"),
      govt: _doubleField(json, "govt", "shareHolding.govt"),
      institute: _doubleField(json, "institute", "shareHolding.institute"),
      public: _doubleField(json, "public", "shareHolding.public"),
      sharesCount: sharesCountMap == null
          ? null
          : Changes.fromJson(sharesCountMap),
      sharesCr: sharesCrMap == null ? null : Changes.fromJson(sharesCrMap),
    );
  }

  Map<String, dynamic> toJson() => {
    "as_on_date": asOnDate,
    "changes": changes?.toJson(),
    "director": director,
    "foreign": foreign,
    "govt": govt,
    "institute": institute,
    "public": public,
    "shares_count": sharesCount?.toJson(),
    "shares_cr": sharesCr?.toJson(),
  };
}

class Changes {
  final double? director;
  final double? foreign;
  final double? govt;
  final double? institute;
  final double? public;

  Changes({
    this.director,
    this.foreign,
    this.govt,
    this.institute,
    this.public,
  });

  Changes copyWith({
    double? director,
    double? foreign,
    double? govt,
    double? institute,
    double? public,
  }) => Changes(
    director: director ?? this.director,
    foreign: foreign ?? this.foreign,
    govt: govt ?? this.govt,
    institute: institute ?? this.institute,
    public: public ?? this.public,
  );

  factory Changes.fromJson(Map<String, dynamic> json) => Changes(
    director: _doubleField(json, "director", "shareHolding.changes.director"),
    foreign: _doubleField(json, "foreign", "shareHolding.changes.foreign"),
    govt: _doubleField(json, "govt", "shareHolding.changes.govt"),
    institute: _doubleField(json, "institute", "shareHolding.changes.institute"),
    public: _doubleField(json, "public", "shareHolding.changes.public"),
  );

  Map<String, dynamic> toJson() => {
    "director": director,
    "foreign": foreign,
    "govt": govt,
    "institute": institute,
    "public": public,
  };
}
