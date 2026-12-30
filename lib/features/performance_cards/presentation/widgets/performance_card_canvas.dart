import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/beyond_logo.dart';
import '../../../players/presentation/widgets/player_avatar.dart';
import '../../domain/performance_card_data.dart';

/// 1080 × 1350 social-media-ready BEYOND 11 cricket performance card.
class PerformanceCardCanvas extends StatelessWidget {
  const PerformanceCardCanvas({
    super.key,
    required this.data,
  });

  final PerformanceCardData data;

  @override
  Widget build(BuildContext context) {
    final player = data.player;
    final perf = data.performance;
    final match = data.match;
    final isFounderAk = player.jerseyNumber == AppConstants.superAdminJerseyNumber;
    final dateStr = DateFormat('dd MMM yyyy').format(match.matchDate);

    return SizedBox(
      width: 1080,
      height: 1350,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.navyDeep,
          border: Border.all(
            color: AppColors.goldPrimary,
            width: isFounderAk ? 14 : 10,
          ),
        ),
        padding: const EdgeInsets.all(56),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Branding Row
            Row(
              children: [
                const BeyondLogo(size: 110),
                const SizedBox(width: 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'BEYOND 11',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 42,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 3,
                        ),
                      ),
                      Text(
                        'OFFICIAL CRICKET CLUB',
                        style: TextStyle(
                          color: AppColors.goldBright,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2.0,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isFounderAk)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.goldPrimary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'FOUNDER • #33',
                      style: TextStyle(
                        color: AppColors.navyDeep,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 36),

            // Award Banner
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 28),
              decoration: BoxDecoration(
                color: AppColors.goldPrimary.withValues(alpha: 0.16),
                border: Border.all(color: AppColors.goldPrimary, width: 2.5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                data.type.awardTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.goldBright,
                  fontSize: 34,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 3,
                ),
              ),
            ),
            const SizedBox(height: 44),

            // Player Photo + Name + Jersey
            Center(
              child: PlayerAvatar(
                name: player.fullName,
                photoUrl: player.photoUrl,
                jerseyNumber: player.jerseyNumber,
                size: 280,
              ),
            ),
            const SizedBox(height: 28),
            Text(
              '${player.fullName.toUpperCase()} – #${player.jerseyNumber}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 52,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'vs ${match.opponent.toUpperCase()} • $dateStr • ${match.format.label.toUpperCase()}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.goldBright,
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 44),

            // Stats Boxes
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (perf.batted) ...[
                    _StatGroupCard(
                      title: 'BATTING PERFORMANCE',
                      items: [
                        ('RUNS', '${perf.runsScored}${perf.isOut ? '' : '*'}'),
                        ('BALLS', '${perf.ballsFaced}'),
                        ('4s / 6s', '${perf.fours} / ${perf.sixes}'),
                        ('SR', perf.battingStrikeRate.toStringAsFixed(1)),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                  if (perf.bowled) ...[
                    _StatGroupCard(
                      title: 'BOWLING PERFORMANCE',
                      items: [
                        ('OVERS', perf.oversBowledString),
                        ('WICKETS', '${perf.wicketsTaken}'),
                        ('RUNS', '${perf.runsConceded}'),
                        ('ECON', perf.bowlingEconomy.toStringAsFixed(2)),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                  if (perf.catches + perf.runOuts + perf.stumpings > 0)
                    _StatGroupCard(
                      title: 'FIELDING PERFORMANCE',
                      items: [
                        ('CATCHES', '${perf.catches}'),
                        ('RUN OUTS', '${perf.runOuts}'),
                        ('STUMPINGS', '${perf.stumpings}'),
                      ],
                    ),
                ],
              ),
            ),

            // Footer
            const Divider(color: AppColors.goldMuted, thickness: 2),
            const SizedBox(height: 12),
            const Text(
              'BEYOND 11 OFFICIAL TEAM APP',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white60,
                fontSize: 20,
                fontWeight: FontWeight.w600,
                letterSpacing: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatGroupCard extends StatelessWidget {
  const _StatGroupCard({
    required this.title,
    required this.items,
  });

  final String title;
  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 28),
      decoration: BoxDecoration(
        color: AppColors.navySurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.goldPrimary.withValues(alpha: 0.45),
          width: 2,
        ),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.goldBright,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: items.map((item) {
              return Column(
                children: [
                  Text(
                    item.$2,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 42,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.$1,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
