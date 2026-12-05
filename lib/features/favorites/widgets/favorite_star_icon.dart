import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The favorite star: an outline until the reply is starred.
class FavoriteStarIcon extends StatelessWidget {
  const FavoriteStarIcon({
    super.key,
    required this.filled,
    required this.size,
    required this.color,
  });

  final bool filled;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => filled
      ? SvgPicture.asset(
          'assets/icons/lucide_star_filled.svg',
          width: size,
          height: size,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        )
      : Icon(LucideIcons.star, size: size, color: color);
}
