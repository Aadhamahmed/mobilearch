import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';

void main() {
  test('reads ALLWAREDCOUNT nested under data', () {
    final count = RealApiMapper.parseTaklefDashboardTableCount({
      'statusCode': 200,
      'message': 'ok',
      'data': {
        'ALLWAREDCOUNT': [
          {'COUNT': 148},
        ],
      },
    });

    expect(count, 148);
  });

  test('reads ALLSADERCOUNT when the number is the only column', () {
    final count = RealApiMapper.parseTaklefDashboardTableCount({
      'statusCode': 200,
      'data': {
        'ALLSADERCOUNT': [
          {'EXPR': '37'},
        ],
      },
    });

    expect(count, 37);
  });
}
