import 'package:flutter_test/flutter_test.dart';

import 'package:inventory_opname/main.dart';

void main() {
  test('home URL menunjuk ke situs Inventaris Pro yang benar', () {
    expect(homeUrl, 'https://inventoryopname.infinityfree.me/');
    expect(homeUrl.startsWith('https://'), isTrue);
  });
}
