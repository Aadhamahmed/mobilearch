import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/sync/document_inbox_purge.dart';

void main() {
  group('unsyncedDistributionPending', () {
    test('a saved distribution that has not been uploaded stays', () {
      expect(
        DocumentInboxPurge.unsyncedDistributionPending(1, 1, null),
        isTrue,
      );
      expect(
        DocumentInboxPurge.unsyncedDistributionPending('1', '1', ''),
        isTrue,
      );
    });

    test('a changed row that was never queued for upload does not stay', () {
      expect(
        DocumentInboxPurge.unsyncedDistributionPending(1, 0, null),
        isFalse,
      );
      expect(
        DocumentInboxPurge.unsyncedDistributionPending(1, 0, ''),
        isFalse,
      );
    });

    test('an uploaded distribution is no longer pending', () {
      expect(
        DocumentInboxPurge.unsyncedDistributionPending(
          1,
          1,
          '2026-10-31 15:00:00',
        ),
        isFalse,
      );
    });

    test('a row with no local edit is not pending', () {
      expect(
        DocumentInboxPurge.unsyncedDistributionPending(0, 0, null),
        isFalse,
      );
      expect(
        DocumentInboxPurge.unsyncedDistributionPending(0, 1, null),
        isFalse,
      );
    });
  });
}
