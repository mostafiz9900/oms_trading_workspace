import 'package:flutter_riverpod/flutter_riverpod.dart';

final orderTypeProvider = Provider<List<String>>((Ref ref) {
  var result = ['Limit', 'Market', 'Market At Best'];
  return result;
});
final validityProvider = Provider<List<String>>((ref) {
  var result = ['Day', 'FOK', 'IOC', 'Session', 'GTC', 'GTD'];
  return result;
});
final typeProvider = Provider<List<String>>((ref) {
  var result = [
    'Placed',
    'Park',
    'Unpark',
    // Block options temporarily disabled — uncomment when Block board is implemented:
    // 'Block',
    // 'Block Park',
    // 'Block Unpark',
  ];
  return result;
});
