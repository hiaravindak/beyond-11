import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import '../theme/app_colors.dart';

/// Official BEYOND 11 crest widget framed with a subtle championship gold ring.
class BeyondLogo extends StatelessWidget {
  const BeyondLogo({
    super.key,
    this.size = 96,
    this.showGoldBorder = true,
  });

  final double size;
  final bool showGoldBorder;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: showGoldBorder
            ? Border.all(
                color: AppColors.goldPrimary,
                width: size >= 80 ? 2.5 : 1.5,
              )
            : null,
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDeep.withValues(alpha: 0.18),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        AppConstants.logoAsset,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return Center(
            child: Text(
              'B11',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.navyPrimary,
                    fontWeight: FontWeight.w800,
                  ),
            ),
          );
        },
      ),
    );
  }
}
