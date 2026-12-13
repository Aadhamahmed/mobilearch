import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/utils/military_rank_formatter.dart';

void main() {
  group('MilitaryRankFormatter Tests', () {
    test('hasRankPrefix detects existing ranks and slashes', () {
      expect(MilitaryRankFormatter.hasRankPrefix('عميد / محمد شوقي'), isTrue);
      expect(MilitaryRankFormatter.hasRankPrefix('لواء / أحمد علي'), isTrue);
      expect(MilitaryRankFormatter.hasRankPrefix('عميد محمد شوقي'), isTrue);
      expect(MilitaryRankFormatter.hasRankPrefix('عقيد أح محمد'), isTrue);
      expect(MilitaryRankFormatter.hasRankPrefix('ملازم أول فلان'), isTrue);
      expect(MilitaryRankFormatter.hasRankPrefix('محمد شوقي'), isFalse);
      expect(MilitaryRankFormatter.hasRankPrefix(''), isFalse);
      expect(MilitaryRankFormatter.hasRankPrefix(null), isFalse);
    });

    test('formatRankAndName formats correctly with rankName', () {
      expect(
        MilitaryRankFormatter.formatRankAndName('محمد شوقي', rankName: 'عميد'),
        equals('عميد / محمد شوقي'),
      );
      expect(
        MilitaryRankFormatter.formatRankAndName('عميد / محمد شوقي', rankName: 'عميد'),
        equals('عميد / محمد شوقي'),
      );
      expect(
        MilitaryRankFormatter.formatRankAndName('عميد محمد شوقي', rankName: 'عميد'),
        equals('عميد / محمد شوقي'),
      );
      expect(
        MilitaryRankFormatter.formatRankAndName('عميد أح محمد شوقي'),
        equals('عميد أح / محمد شوقي'),
      );
      expect(
        MilitaryRankFormatter.formatRankAndName('لواء - توفيق مختار'),
        equals('لواء / توفيق مختار'),
      );
      expect(
        MilitaryRankFormatter.formatRankAndName('', rankName: 'عميد'),
        equals('عميد'),
      );
      expect(
        MilitaryRankFormatter.formatRankAndName('No Name Available', rankName: 'عميد'),
        equals('عميد'),
      );
    });
  });
}
