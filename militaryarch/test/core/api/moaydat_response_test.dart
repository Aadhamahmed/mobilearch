import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';

void main() {
  final payload = base64Encode(List<int>.filled(8, 65));

  test('every moaydat entry is a supporting file', () {
    final files = RealApiMapper.normalizeMoaydatResponse([
      {'FileBytes': payload, 'Extension': 'pdf'},
      {'FileBytes': payload, 'Extension': 'jpg'},
    ], 'DOC1');

    expect(files, hasLength(2));
    expect(files.every((file) => file.isMain == false), isTrue);
    expect(files[0].extension, 'pdf');
    expect(files[1].extension, 'jpg');
  });

  test('an empty or unrecognized payload yields no files', () {
    expect(RealApiMapper.normalizeMoaydatResponse([], 'DOC1'), isEmpty);
    expect(
      RealApiMapper.normalizeMoaydatResponse({'other': 1}, 'DOC1'),
      isEmpty,
    );
    expect(
      RealApiMapper.normalizeMoaydatResponse({
        'data': [
          {'FileBytes': payload, 'Extension': 'pdf'},
        ],
      }, 'DOC1'),
      hasLength(1),
    );
  });
}
