// To parse this JSON data, do
//
//     final favMarketResponse = favMarketResponseFromMap(jsonString);

import 'dart:convert';

List<FavMarketResponse> favMarketResponseFromMap(dynamic str) =>
    List<FavMarketResponse>.from(
      (str as List<dynamic>).map((x) => FavMarketResponse.fromMap(x)),
    );

String favMarketResponseToMap(List<FavMarketResponse> data) =>
    json.encode(List<dynamic>.from(data.map((x) => x.toMap())));

class FavMarketResponse {
  final int? id;
  final String? ticker;
  final String? group;
  final String? oderBook;
  final dynamic order;
  final int? tableId;

  FavMarketResponse({
    this.id,
    this.ticker,
    this.group,
    this.oderBook,
    this.order,
    this.tableId,
  });

  FavMarketResponse copyWith({
    int? id,
    String? ticker,
    String? group,
    String? oderBook,
    dynamic order,
    int? tableId,
  }) => FavMarketResponse(
    id: id ?? this.id,
    ticker: ticker ?? this.ticker,
    group: group ?? this.group,
    oderBook: oderBook ?? this.oderBook,
    order: order ?? this.order,
    tableId: tableId ?? this.tableId,
  );

  static int? _asInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim());
  }

  factory FavMarketResponse.fromMap(Map<String, dynamic> json) =>
      FavMarketResponse(
        id: _asInt(json["id"]),
        ticker: json["ticker"]?.toString(),
        group: json["group"]?.toString(),
        oderBook: json["oder_book"]?.toString(),
        order: json["order"],
        tableId: _asInt(json["table_id"]),
      );

  Map<String, dynamic> toMap() => {
    "id": id,
    "ticker": ticker,
    "group": group,
    "oder_book": oderBook,
    "order": order,
    "table_id": tableId,
  };
}
