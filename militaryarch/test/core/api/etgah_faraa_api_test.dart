import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:newmsdcarcheive/core/api/app_config.dart';
import 'package:newmsdcarcheive/core/api/dio_helper.dart';
import 'package:newmsdcarcheive/core/api/mock_api_service.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/api/real_api_service.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CapturingHttpAdapter implements HttpClientAdapter {
  RequestOptions? lastOptions;
  String responseJson;

  _CapturingHttpAdapter({
    required this.responseJson,
  });

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastOptions = options;
    return ResponseBody.fromString(
      responseJson,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(Get.reset);

  group('etgahfaraa response normalization', () {
    test('normalizes direct list under data envelope into DOCS list', () {
      final raw = {
        'statusCode': 200,
        'data': [
          {'DOC_ID': '101', 'DOC_TITLE': 'مكاتبة وارد اتجاه'},
        ],
      };

      final normalized = RealApiMapper.normalizeDocumentsResponse(raw);
      expect(normalized['DOCS'], isA<List>());
      expect((normalized['DOCS'] as List).length, 1);
      expect((normalized['DOCS'] as List).first['DOC_ID'], '101');
    });

    test('normalizes lowercase docs key into DOCS', () {
      final raw = {
        'statusCode': 200,
        'data': {
          'docs': [
            {'DOC_ID': '202', 'DOC_TITLE': 'مكاتبة فرع'},
          ],
        },
      };

      final normalized = RealApiMapper.normalizeDocumentsResponse(raw);
      expect(normalized['DOCS'], isA<List>());
      expect((normalized['DOCS'] as List).first['DOC_ID'], '202');
    });
  });

  group('etgahfaraa request builder & default week range', () {
    test('builds exact docswared3 body keys without extra fields', () {
      expect(RealApiService.etgahFaraaPath, 'etgahfaraa');

      final body = RealApiService.buildEtgahFaraaRequestBody(
        unitDeptCode: '17755',
        fromDate: '2026-11-18',
        toDate: '2026-11-24',
      );

      expect(body, {
        'unitDeptCode': '17755',
        'FROM_DATE': '2026-11-18',
        'TO_DATE': '2026-11-24',
      });
    });

    test('defaults to 7-day inclusive week like recent wared', () {
      final expectedWeek = RealApiMapper.defaultWaredWeekRange();
      final resolved = RealApiMapper.resolveEtgahFaraaDateRange();

      expect(resolved.from, RealApiMapper.formatPathDate(expectedWeek.from));
      expect(resolved.to, RealApiMapper.formatPathDate(expectedWeek.to));
    });

    test('respects explicit custom fromDate and toDate', () {
      final resolved = RealApiMapper.resolveEtgahFaraaDateRange(
        fromDate: '2026-10-01',
        toDate: '2026-10-15',
      );

      expect(resolved.from, '10-01-2026');
      expect(resolved.to, '10-15-2026');
    });
  });

  group('RealApiService.getWaredDirectionBranchDocuments', () {
    test('POSTs to api/ArchiveMobile/etgahfaraa with user branch_code and default 7-day range',
        () async {
      Get.reset();
      SharedPreferences.setMockInitialValues({
        'token': 'test-token',
        'login_user': jsonEncode({
          'nid': '28405211900151',
          'branch_code': '17755',
          'mgr_level': '',
        }),
      });
      final prefs = await SharedPreferences.getInstance();
      Get.put<MyServices>(MyServices()..sharedPreferences = prefs);

      await DioHelper.init();
      final adapter = _CapturingHttpAdapter(
        responseJson: jsonEncode({
          'statusCode': 200,
          'data': {
            'DOCS': [
              {
                'DOC_ID': '9001',
                'DOC_NUMBER': '120/2026',
                'DOC_TITLE': 'مكاتبة واردة للفرع',
              },
            ],
            'DISTRIBUTIONSDOCS': [],
          },
        }),
      );
      DioHelper.dio.httpClientAdapter = adapter;

      final api = RealApiService();
      final result = await api.getWaredDirectionBranchDocuments('test-token');

      expect(result.isSuccess, isTrue);
      expect(adapter.lastOptions, isNotNull);
      expect(adapter.lastOptions!.method, 'POST');
      expect(
        adapter.lastOptions!.uri.toString(),
        '${AppConfig.baseUrl}etgahfaraa',
      );

      final expectedWeek = RealApiMapper.defaultWaredWeekRange();
      expect(adapter.lastOptions!.data, {
        'unitDeptCode': '17755',
        'FROM_DATE': RealApiMapper.formatPathDate(expectedWeek.from),
        'TO_DATE': RealApiMapper.formatPathDate(expectedWeek.to),
      });

      final docs = result.data!['DOCS'] as List;
      expect(docs.length, 1);
      expect(docs.first['DOC_ID'], '9001');
    });

    test('falls back to user_data branch_code and sends explicit dates when provided',
        () async {
      Get.reset();
      SharedPreferences.setMockInitialValues({
        'token': 'test-token',
        'user_data': jsonEncode({
          'role': 3,
          'branch_code': 20400.0,
        }),
      });
      final prefs = await SharedPreferences.getInstance();
      Get.put<MyServices>(MyServices()..sharedPreferences = prefs);

      await DioHelper.init();
      final adapter = _CapturingHttpAdapter(
        responseJson: jsonEncode({
          'statusCode': 200,
          'data': {'DOCS': []},
        }),
      );
      DioHelper.dio.httpClientAdapter = adapter;

      final api = RealApiService();
      final result = await api.getWaredDirectionBranchDocuments(
        'test-token',
        fromDate: '2026-11-01',
        toDate: '2026-11-10',
      );

      expect(result.isSuccess, isTrue);
      expect(adapter.lastOptions!.data, {
        'unitDeptCode': '20400',
        'FROM_DATE': '11-01-2026',
        'TO_DATE': '11-10-2026',
      });
    });

    test('MockApiService satisfies getWaredDirectionBranchDocuments', () async {
      final api = MockApiService();
      final result = await api.getWaredDirectionBranchDocuments('mock-token');

      expect(result.isSuccess, isTrue);
      expect((result.data!['DOCS'] as List), isNotEmpty);
    });
  });
}
