import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/models.dart';

typedef DemoVariant = ({String label, String suffix, int price, int stock});
typedef _Row = Map<String, dynamic>;

/// Only the immutable input is shared. Each store owns its stock and prices.
class DemoCatalog {
  static late final _Row _data;
  static Future<void>? _loading;
  static Future<void> load({Future<String> Function(String)? read}) =>
      _loading ??= _load(read ?? rootBundle.loadString);

  static Future<void> _load(Future<String> Function(String) read) async {
    _data = jsonDecode(await read('assets/demo/catalog.json')) as _Row;
  }

  static Iterable<_Row> _rows(String key) => (_data[key] as List).cast<_Row>();

  final products = {
    for (final p in _rows('products'))
      p['id'] as String: Product(
        id: p['id'],
        name: p['name'],
        categoryId: p['categoryId'],
        price: p['price'],
        stock: p['stock'],
        cost: p['cost'],
        description: p['description'],
        imageUrl: p['imageUrl'],
        sku: p['sku'],
      ),
  };
  final categories = [
    for (final c in _rows('categories')) ProductCategory(c['id'], c['name']),
  ];
  final services = [
    for (final s in _rows('services'))
      CareService(
        id: s['id'],
        name: s['name'],
        price: s['price'],
        durationMinutes: s['durationMinutes'],
        imageUrl: s['imageUrl'],
      ),
  ];
  final variants = (_data['variants'] as _Row).map(
    (id, entries) => MapEntry(
      id,
      (entries as _Row).map<String, DemoVariant>(
        (key, v) => MapEntry(key, (
          label: v['label'],
          suffix: v['suffix'],
          price: v['price'],
          stock: v['stock'],
        )),
      ),
    ),
  );
}
