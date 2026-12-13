import 'dart:convert';

import 'remote_document_file.dart';
import '../utils/military_rank_formatter.dart';

/// Maps responses from the real milplatform server to the app's internal format.
class RealApiMapper {
  RealApiMapper._();

  /// Converts JSON numeric IDs to clean strings (e.g. 27005051201292.0 → 27005051201292).
  static String normalizeNumericId(dynamic value) {
    if (value == null) return '';
    if (value is int) return value.toString();
    if (value is double) {
      if (value == value.truncateToDouble()) {
        return value.toInt().toString();
      }
      return value.toString();
    }
    final text = value.toString().trim();
    if (RegExp(r'^\d+\.0$').hasMatch(text)) {
      return text.substring(0, text.length - 2);
    }
    return text;
  }

  static Map<String, dynamic> normalizeLoginResponse(
    dynamic raw,
    String username,
  ) {
    if (_isLoginFailurePayload(raw)) {
      return _loginFailure();
    }

    var data = _asMap(raw);

    // ArchiveMobile: { statusCode, message, data: { token, user: [...] } }
    if (data.containsKey('data') && data['data'] is Map) {
      final statusCode = data['statusCode'];
      if (statusCode is num && statusCode.toInt() != 200) {
        return {
          'success': false,
          'message':
              data['message']?.toString() ?? loginCredentialsError,
        };
      }
      data = Map<String, dynamic>.from(data['data'] as Map);
    }

    if (data.isEmpty && _isLoginFailurePayload(raw)) {
      return _loginFailure();
    }

    if (data.containsKey('success') && _isLoginFailureFlag(data['success'])) {
      return _loginFailure();
    }

    // Real server: { success, token, user: [{ NID, USERNAME, ... }] }
    if (data.containsKey('token') && data['user'] is List) {
      final users = data['user'] as List;
      if (users.isEmpty || _isLoginFailurePayload(users.first)) {
        return _loginFailure();
      }

      final first = users.first;
      if (first is! Map) {
        return _loginFailure();
      }

      final mappedUser =
          _mapServerUser(Map<String, dynamic>.from(first), username);
      if (_isInvalidLoginUser(mappedUser)) {
        return _loginFailure();
      }

      return {
        'success': true,
        'token': data['token']?.toString() ?? '',
        'user': mappedUser,
      };
    }

    // Phase Two contract: user is a single object
    if (data['user'] is Map && data.containsKey('token')) {
      if (_isLoginFailureFlag(data['success'])) {
        return _loginFailure();
      }

      final userMap = Map<String, dynamic>.from(data['user'] as Map);
      final mappedUser = _mapServerUser(userMap, username);
      if (_isInvalidLoginUser(mappedUser)) {
        return _loginFailure();
      }

      return {
        'success': true,
        'token': data['token']?.toString() ?? '',
        'user': mappedUser,
      };
    }

    // Legacy MainData.json-like payload
    final userInfo = _firstMap(data['USERINFO']);
    if (userInfo != null) {
      final info = userInfo;
      final unitInfo = _firstMap(data['UNITINFO']);

      final rankName = info['RANK_NAME']?.toString().trim() ?? '';
      final offName = info['OFF_NAME']?.toString().trim() ?? '';
      final rawDisplayName = info['DISPLAY_NAME']?.toString().trim() ?? '';
      final displayName = rawDisplayName.isNotEmpty
          ? rawDisplayName
          : (rankName.isNotEmpty && offName.isNotEmpty
              ? '$rankName / $offName'
              : (offName.isNotEmpty ? offName : rankName));

      return {
        'success': true,
        'token': normalizeNumericId(info['NID']).isEmpty
            ? username
            : normalizeNumericId(info['NID']),
        'user': _mapServerUser({
          'NID': info['NID'],
          'DISPLAY_NAME': displayName,
          'RANK_NAME': rankName,
          'OFF_NAME': offName,
          'USERNAME': info['USER_NAME'] ?? username,
          'RANK_ID': info['RANK_NO'],
          'PHOTO_PATH': 'commandor.png',
          'JOB_NAME': info['JOB_NAME'],
          'ROLE': 3,
          'BIOMETRIC_LOGIN': 0,
          'UNIT_NAME': unitInfo?['BRANCH_NAME'],
          'UNIT_LOGO_PATH': 'unitlogo.png',
          'LAST_LOGIN': '',
          'BRANCH_CODE': info['BRANCH_NO'],
          'MGR_LEVEL': info['MGR_LEVEL'],
        }, username),
        'definition': normalizeDefinitionResponse(data),
      };
    }

    return {
      'success': false,
      'message': loginCredentialsError,
    };
  }

  static const String loginCredentialsError =
      'اسم المستخدم أو كلمة المرور غير صحيحة';

  static Map<String, dynamic> _loginFailure() => {
        'success': false,
        'message': loginCredentialsError,
      };

  static bool _isLoginFailurePayload(dynamic raw) {
    if (raw == null) return false;
    if (raw is num && raw == 0) return true;
    if (raw is String) {
      final trimmed = raw.trim();
      return trimmed == '0' || trimmed == '0.0';
    }
    return false;
  }

  static bool _isLoginFailureFlag(dynamic success) {
    if (success == false) return true;
    if (success is num && success == 0) return true;
    if (success is String) {
      final value = success.trim().toLowerCase();
      return value == '0' || value == 'false';
    }
    return false;
  }

  static bool _isInvalidLoginUser(Map<String, dynamic> user) {
    final nid = normalizeNumericId(user['nid']);
    final role = user['role'];
    final roleValue = role is num ? role.toInt() : int.tryParse('$role') ?? 0;
    return nid.isEmpty || nid == '0' || roleValue == 0;
  }

  /// Converts getJsonFile response to the internal definition format.
  static Map<String, dynamic> normalizeDefinitionResponse(dynamic raw) {
    final root = _asMap(raw);
    final data = _asMap(root['data'] ?? root['Data'] ?? root);
    final normalized = Map<String, dynamic>.from(data);

    final userInfo = _firstMap(data['USERINFO']);
    if (userInfo != null) normalized['USERINFO'] = userInfo;

    final unitInfo = _firstMap(data['UNITINFO']);
    if (unitInfo != null) normalized['UNITINFO'] = unitInfo;

    for (final key in [
      'OFFICERS',
      'BRANCHES',
      'TOPLEVELS',
      'SIGNATURES',
      'TASHERAT',
    ]) {
      if (data[key] is List) {
        normalized[key] = data[key];
      }
    }

    return normalized;
  }

  /// MM-DD-YYYY format used in Wareddocs/Saderdocs requests.
  static String formatPathDate(DateTime date) {
    return '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}-'
        '${date.year}';
  }

  static DateTime parsePathDate(String? value, DateTime fallback) {
    if (value == null || value.isEmpty) return fallback;

    final trimmed = value.trim();
    final slashParts = trimmed.split('/');
    if (slashParts.length == 3) {
      final year = int.tryParse(slashParts[0]);
      final month = int.tryParse(slashParts[1]);
      final day = int.tryParse(slashParts[2]);
      if (year != null && month != null && day != null) {
        return DateTime(year, month, day);
      }
    }

    final dashParts = trimmed.split('-');
    if (dashParts.length == 3) {
      final a = int.tryParse(dashParts[0]);
      final b = int.tryParse(dashParts[1]);
      final c = int.tryParse(dashParts[2]);
      if (a != null && b != null && c != null) {
        if (a > 31) {
          return DateTime(a, b, c);
        }
        // MM-DD-YYYY
        return DateTime(c, a, b);
      }
    }

    return fallback;
  }

  /// Past week through today — default for sync and date filter.
  static const int defaultSyncDays = 7;

  static DateTime defaultSyncFromDate() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return today.subtract(const Duration(days: defaultSyncDays));
  }

  static DateTime defaultSyncToDate() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  static ({DateTime from, DateTime to}) defaultFilterDateRange() {
    return (from: defaultSyncFromDate(), to: defaultSyncToDate());
  }

  static ({String from, String to}) resolveDocumentDateRange({
    String? fromDate,
    String? toDate,
    DateTime? defaultFrom,
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var from = parsePathDate(
      fromDate,
      defaultFrom ?? defaultSyncFromDate(),
    );
    var to = parsePathDate(toDate, today);

    if (from.isAfter(to)) {
      final earlier = to;
      to = from;
      from = earlier;
    }

    return (from: formatPathDate(from), to: formatPathDate(to));
  }

  /// Default: past 7 days. Custom range when user picks dates in UI.
  static ({String from, String to}) resolveWaredDateRange({
    String? fromDate,
    String? toDate,
  }) {
    if (fromDate != null || toDate != null) {
      return resolveDocumentDateRange(fromDate: fromDate, toDate: toDate);
    }
    return resolveDocumentDateRange(
      fromDate: formatPathDate(defaultSyncFromDate()),
      toDate: null,
    );
  }

  /// Default: past 7 days. Custom range when user picks dates in UI.
  static ({String from, String to}) resolveSaderDateRange({
    String? fromDate,
    String? toDate,
  }) {
    if (fromDate != null || toDate != null) {
      return resolveDocumentDateRange(fromDate: fromDate, toDate: toDate);
    }
    return resolveDocumentDateRange(
      fromDate: formatPathDate(defaultSyncFromDate()),
      toDate: null,
    );
  }

  static String resolvePathDate(String? value, DateTime fallback) {
    return formatPathDate(parsePathDate(value, fallback));
  }

  static Map<String, String>? readLoginUserContext(
    Map<String, dynamic> loginUser,
  ) {
    final nid = normalizeNumericId(loginUser['nid']);
    final branchCode = normalizeNumericId(loginUser['branch_code']);
    if (nid.isEmpty || branchCode.isEmpty) return null;
    return {'nid': nid, 'branch_code': branchCode};
  }

  /// Saderdocs uses the unit code (HIA_UNIT_CODE), not the commander's branch.
  static Map<String, String>? readSaderApiContext(
    Map<String, dynamic> loginUser, {
    Map<String, dynamic>? unitInfo,
  }) {
    final nid = normalizeNumericId(loginUser['nid']);
    if (nid.isEmpty) return null;

    var unitCode = normalizeNumericId(loginUser['sader_unit_code']);
    if (unitCode.isEmpty) {
      unitCode = normalizeNumericId(loginUser['calc_tnz_unit_code']);
    }
    if (unitCode.isEmpty) {
      unitCode = normalizeNumericId(loginUser['hia_unit_code']);
    }
    if (unitCode.isEmpty && unitInfo != null) {
      unitCode = normalizeNumericId(
        unitInfo['CALC_TNZ_UNIT_CODE'] ??
            unitInfo['HIA_UNIT_CODE'] ??
            unitInfo['BRANCH_NO'],
      );
    }
    if (unitCode.isEmpty) {
      unitCode = normalizeNumericId(loginUser['branch_code']);
    }
    if (unitCode.isEmpty) return null;

    return {'nid': nid, 'unit_code': unitCode};
  }

  static Map<String, dynamic> normalizeDocumentsResponse(dynamic raw) {
    final root = _asMap(raw);
    final data = _asMap(root['data'] ?? root['Data'] ?? root);
    return Map<String, dynamic>.from(data);
  }

  /// POST getComments — data.NOTES[{DOC_ID, NOTES, NOTE_DATE, OFF_NAME, ...}]
  static List<Map<String, dynamic>> normalizeArchiveCommentsResponse(
    dynamic raw,
  ) {
    final root = _asMap(raw);
    final data = _asMap(root['data'] ?? root['Data'] ?? root);
    final notes = data['NOTES'] ?? data['notes'] ?? root['NOTES'];
    if (notes is! List) return const [];
    return notes
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  static Map<String, dynamic>? firstMap(dynamic value) => _firstMap(value);

  static Map<String, dynamic>? _firstMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is List && value.isNotEmpty && value.first is Map) {
      return Map<String, dynamic>.from(value.first as Map);
    }
    return null;
  }

  static Map<String, dynamic> _mapServerUser(
    Map<String, dynamic> raw,
    String username,
  ) {
    String field(String upper, String lower) =>
        raw[upper]?.toString() ?? raw[lower]?.toString() ?? '';

    int intField(String upper, String lower) {
      final value = raw[upper] ?? raw[lower];
      if (value is num) return value.toInt();
      return int.tryParse(value?.toString() ?? '') ?? 0;
    }

    final photo = field('PHOTO_PATH', 'photo_path');
    final unitLogo = field('UNIT_LOGO_PATH', 'unit_logo_path');
    final hiaUnitCode = normalizeNumericId(
      raw['HIA_UNIT_CODE'] ?? raw['hia_unit_code'],
    );
    final calcUnitCode = normalizeNumericId(
      raw['CALC_TNZ_UNIT_CODE'] ?? raw['calc_tnz_unit_code'],
    );

    final rawDisplayName = field('DISPLAY_NAME', 'display_name');
    final rankName = field('RANK_NAME', 'rank_name');
    final offName = field('OFF_NAME', 'off_name');
    var resolvedDisplayName = rawDisplayName.isNotEmpty ? rawDisplayName : offName;
    if (resolvedDisplayName.isNotEmpty && rankName.isNotEmpty) {
      resolvedDisplayName = MilitaryRankFormatter.formatRankAndName(
        resolvedDisplayName,
        rankName: rankName,
      );
    } else if (resolvedDisplayName.isNotEmpty) {
      resolvedDisplayName = MilitaryRankFormatter.formatRankAndName(resolvedDisplayName);
    }

    return {
      'nid': normalizeNumericId(raw['NID'] ?? raw['nid']),
      'display_name': resolvedDisplayName,
      'username': field('USERNAME', 'username').isEmpty
          ? username
          : field('USERNAME', 'username'),
      'rank_id': normalizeNumericId(raw['RANK_ID'] ?? raw['rank_id']),
      'photo_path': photo.isEmpty ? 'commandor.png' : photo,
      'job_name': field('JOB_NAME', 'job_name'),
      'role': intField('ROLE', 'role'),
      'biometric_login': intField('BIOMETRIC_LOGIN', 'biometric_login'),
      'unit_name': field('UNIT_NAME', 'unit_name'),
      'unit_logo_path': unitLogo.isEmpty ? 'unitlogo.png' : unitLogo,
      'last_login': field('LAST_LOGIN', 'last_login'),
      'branch_code': _optionalNumericId(raw, 'BRANCH_CODE', 'branch_code'),
      'mgr_level': _optionalNumericId(raw, 'MGR_LEVEL', 'mgr_level'),
      'calc_tnz_unit_code': calcUnitCode.isNotEmpty ? calcUnitCode : null,
      'hia_unit_code': hiaUnitCode.isNotEmpty ? hiaUnitCode : calcUnitCode,
    };
  }

  static String? _optionalNumericId(
    Map<String, dynamic> raw,
    String upper,
    String lower,
  ) {
    final value = raw[upper] ?? raw[lower];
    if (value == null) return null;
    final text = normalizeNumericId(value);
    return text.isEmpty ? null : text;
  }

  /// POST Getsignatureimages — data.imagepaths[{FileName, Base64Data}]
  static List<Map<String, String>> normalizeSignatureImagesResponse(
    dynamic raw,
  ) {
    final root = _asMap(raw);
    final data = _asMap(root['data'] ?? root['Data'] ?? root);
    final paths = data['imagepaths'] ??
        data['imagePaths'] ??
        data['Imagepaths'] ??
        data['ImagePaths'];

    if (paths is! List) return [];

    final items = <Map<String, String>>[];
    for (final entry in paths) {
      if (entry is! Map) continue;
      final map = Map<String, dynamic>.from(entry);
      final fileName =
          map['FileName']?.toString() ?? map['fileName']?.toString() ?? '';
      final base64Data = map['Base64Data']?.toString() ??
          map['base64Data']?.toString() ??
          '';
      if (fileName.isEmpty || base64Data.isEmpty) continue;
      items.add({'fileName': fileName, 'base64Data': base64Data});
    }
    return items;
  }

  /// يفك base64 خام أو data URI (data:image/png;base64,...).
  static List<int>? decodeBase64Payload(String raw) {
    var text = raw.trim();
    if (text.isEmpty) return null;

    final comma = text.indexOf(',');
    if (text.startsWith('data:') && comma != -1) {
      text = text.substring(comma + 1);
    }

    try {
      return base64Decode(text);
    } catch (_) {
      return null;
    }
  }

  /// GETFILES — array: [0]=main doc (raw base64), [1..]=attachments
  /// ({FileBytes, Extension}) or legacy raw base64 strings.
  static List<RemoteDocumentFile> normalizeGetFilesResponse(
    dynamic raw,
    String docId,
  ) {
    var data = raw;
    if (data is String) {
      final text = data.trim();
      if (text.startsWith('[')) {
        try {
          data = jsonDecode(text);
        } catch (_) {
          data = raw;
        }
      }
    }

    if (data is List) {
      final results = <RemoteDocumentFile>[];
      for (var i = 0; i < data.length; i++) {
        final parsed = _parseGetFilesEntry(data[i], i, docId);
        if (parsed != null) results.add(parsed);
      }
      return results;
    }

    final bytes = _decodeSingleFileBytes(raw);
    if (bytes != null && bytes.isNotEmpty) {
      return [
        RemoteDocumentFile(
          bytes: bytes,
          fileName: '$docId.pdf',
          isMain: true,
        ),
      ];
    }

    return [];
  }

  /// Decodes GETFILES response — main document bytes only (legacy).
  static List<int>? decodeDocumentFileResponse(dynamic raw) {
    final files = normalizeGetFilesResponse(raw, '');
    if (files.isEmpty) return null;

    for (final file in files) {
      if (file.isMain && file.bytes.isNotEmpty) return file.bytes;
    }
    return files.first.bytes.isNotEmpty ? files.first.bytes : null;
  }

  static RemoteDocumentFile? _parseGetFilesEntry(
    dynamic entry,
    int index,
    String docId,
  ) {
    final bytes = _decodeSingleFileBytes(entry);
    if (bytes == null || bytes.isEmpty) return null;

    var fileName = _readFileNameFromEntry(entry);
    if (fileName == null || fileName.isEmpty) {
      final ext = _readExtensionFromEntry(entry);
      if (ext != null && ext.isNotEmpty) {
        fileName =
            index == 0 ? '$docId.$ext' : 'attachment_$index.$ext';
      } else {
        fileName = index == 0 ? '$docId.pdf' : 'attachment_$index.pdf';
      }
    }

    return RemoteDocumentFile(
      bytes: bytes,
      fileName: fileName,
      isMain: index == 0,
    );
  }

  static String? _readFileNameFromEntry(dynamic entry) {
    if (entry is! Map) return null;
    final map = Map<String, dynamic>.from(entry);
    for (final key in [
      'FileName',
      'fileName',
      'FILE_NAME',
      'name',
      'Name',
    ]) {
      final value = map[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  static String? _readExtensionFromEntry(dynamic entry) {
    if (entry is! Map) return null;
    final map = Map<String, dynamic>.from(entry);
    for (final key in [
      'Extension',
      'extension',
      'FileExtension',
      'fileExtension',
      'EXT',
    ]) {
      final value = map[key]?.toString().trim();
      if (value != null && value.isNotEmpty) {
        return value.replaceFirst('.', '').toLowerCase();
      }
    }
    return null;
  }

  static List<int>? _decodeSingleFileBytes(dynamic raw) {
    if (raw == null) return null;

    if (raw is List<int>) return raw;
    if (raw is List<num>) return raw.map((n) => n.toInt()).toList();

    final base64Text = _extractBase64Payload(raw);
    if (base64Text == null || base64Text.isEmpty) return null;

    return decodeBase64Payload(base64Text);
  }

  static String? _extractBase64Payload(dynamic raw) {
    if (raw == null) return null;

    if (raw is String) {
      var text = raw.trim();
      if (text.startsWith('[')) {
        try {
          final decoded = jsonDecode(text);
          return _extractBase64Payload(decoded);
        } catch (_) {
          return null;
        }
      }
      if (text.startsWith('"') && text.endsWith('"') && text.length > 1) {
        text = text.substring(1, text.length - 1);
      }
      return text;
    }

    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      for (final key in [
        'FileBytes',
        'fileBytes',
        'Base64Data',
        'base64Data',
        'file',
        'data',
        'content',
        'base64',
        'FILE',
      ]) {
        if (map.containsKey(key)) {
          return _extractBase64Payload(map[key]);
        }
      }
    }

    return null;
  }

  static Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is List && raw.isNotEmpty && raw.first is Map) {
      return Map<String, dynamic>.from(raw.first as Map);
    }
    if (raw is String && raw.isNotEmpty) {
      final decoded = jsonDecode(raw);
      return _asMap(decoded);
    }
    return {};
  }
}
