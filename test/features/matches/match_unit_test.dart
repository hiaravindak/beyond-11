import 'package:beyond_11/features/matches/domain/cricket_match.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MatchFormat and MatchStatus', () {
    test('parses all match formats and statuses', () {
      expect(MatchFormat.fromString('overs10'), MatchFormat.overs10);
      expect(MatchFormat.fromString('overs15'), MatchFormat.overs15);
      expect(MatchFormat.fromString('overs20'), MatchFormat.overs20);
      expect(MatchFormat.fromString('overs25'), MatchFormat.overs25);
      expect(MatchFormat.fromString('custom'), MatchFormat.custom);

      expect(MatchStatus.fromString('upcoming'), MatchStatus.upcoming);
      expect(MatchStatus.fromString('live'), MatchStatus.live);
      expect(MatchStatus.fromString('completed'), MatchStatus.completed);
      expect(MatchStatus.fromString('cancelled'), MatchStatus.cancelled);
    });
  });

  group('formatMatchCountdown', () {
    test('formats days, hours, minutes, and started states', () {
      final now = DateTime(2026, 12, 29, 10, 0);

      expect(
        formatMatchCountdown(now.add(const Duration(days: 2, hours: 3)), now),
        '2d 3h left',
      );
      expect(
        formatMatchCountdown(now.add(const Duration(hours: 4, minutes: 15)), now),
        '4h 15m left',
      );
      expect(
        formatMatchCountdown(now.add(const Duration(minutes: 25)), now),
        '25m left',
      );
      expect(
        formatMatchCountdown(now.subtract(const Duration(minutes: 5)), now),
        'Started',
      );
    });
  });
}
