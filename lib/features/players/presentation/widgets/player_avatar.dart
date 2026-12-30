import 'package:material_ui/material_ui.dart';

import '../../../../core/storage/signed_network_image.dart';
import '../../../../core/theme/app_colors.dart';

class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.jerseyNumber,
    this.size = 56,
  });

  final String name;
  final String? photoUrl;
  final int? jerseyNumber;
  final double size;

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'B11';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.navySurface,
            border: Border.all(
              color: AppColors.goldPrimary,
              width: size >= 72 ? 2.5 : 1.5,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: photoUrl != null && photoUrl!.isNotEmpty
              ? SignedNetworkImage(
                  imageRef: photoUrl!,
                  fit: BoxFit.cover,
                  cacheDimension:
                      (size * MediaQuery.devicePixelRatioOf(context)).round(),
                  placeholder: _InitialsFallback(
                    initials: _initials,
                    size: size,
                  ),
                  errorWidget: _InitialsFallback(
                    initials: _initials,
                    size: size,
                  ),
                )
              : _InitialsFallback(initials: _initials, size: size),
        ),
        if (jerseyNumber != null)
          Positioned(
            right: -4,
            bottom: -4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.goldPrimary,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.navyPrimary, width: 1.5),
              ),
              child: Text(
                '#${jerseyNumber!.toString().padLeft(2, '0')}',
                style: TextStyle(
                  color: AppColors.navyDeep,
                  fontSize: size >= 72 ? 12 : 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _InitialsFallback extends StatelessWidget {
  const _InitialsFallback({required this.initials, required this.size});

  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        initials,
        style: TextStyle(
          color: AppColors.goldBright,
          fontSize: size * 0.34,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
