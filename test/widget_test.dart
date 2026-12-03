import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:inventory_opname/main.dart';

void main() {
  test('home URL menunjuk ke situs Inventaris Pro yang benar', () {
    expect(homeUrl, 'https://inventoryopname.infinityfree.me/');
    expect(homeUrl.startsWith('https://'), isTrue);
  });

  test('hook JavaScript valid menurut node --check', () async {
    // PELAJARAN v+3/v+4: escape `\/` di string Dart dihapus Dart, sehingga
    // regex JS di hook menjadi sintaks tidak valid dan SELURUH hook mati
    // diam-diam. Test ini menangkap itu sebelum build: node --check
    // memvalidasi JS hasil akhir (sesudah pemrosesan string Dart).
    try {
      await Process.run('node', ['--version']);
    } catch (_) {
      // node tidak ada di mesin ini — lewati tanpa menggagalkan test.
      return;
    }
    final dir = await Directory.systemTemp.createTemp('inv-hook-');
    try {
      final file = File('${dir.path}/hook.js');
      await file.writeAsString(kInventarisWebHook);
      final result = await Process.run('node', [
        '--check',
        file.path,
      ]);
      expect(
        result.exitCode,
        0,
        reason: 'Hook JS tidak valid: ${result.stderr}',
      );
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
