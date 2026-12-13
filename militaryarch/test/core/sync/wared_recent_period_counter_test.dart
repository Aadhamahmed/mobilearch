import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/sync/wared_recent_period_counter.dart';

void main() {
  setUp(WaredRecentPeriodCounter.debugReset);

  test('period total keeps finished letters and grows when a new one arrives', () {
    final start = DateTime(2026, 10, 3);
    final end = DateTime(2026, 10, 10);

    WaredRecentPeriodCounter.absorb(start, end, ['a', 'b', 'c']);
    WaredRecentPeriodCounter.absorb(start, end, ['c', 'd']);
    expect(WaredRecentPeriodCounter.total(start, end), 4);

    WaredRecentPeriodCounter.rememberLeftRecent('a', DateTime(2026, 10, 5));
    WaredRecentPeriodCounter.absorb(start, end, ['b', 'c']);
    expect(WaredRecentPeriodCounter.total(start, end), 4);

    WaredRecentPeriodCounter.rememberLeftRecent('gone', DateTime(2026, 10, 4));
    expect(WaredRecentPeriodCounter.total(start, end), 5);

    WaredRecentPeriodCounter.absorb(start, end, ['e']);
    expect(WaredRecentPeriodCounter.total(start, end), 6);
  });

  test('a finished letter outside the period does not join this total', () {
    final start = DateTime(2026, 10, 3);
    final end = DateTime(2026, 10, 10);
    WaredRecentPeriodCounter.absorb(start, end, ['a']);
    WaredRecentPeriodCounter.rememberLeftRecent('z', DateTime(2026, 9, 1));
    expect(WaredRecentPeriodCounter.total(start, end), 1);
  });
}
