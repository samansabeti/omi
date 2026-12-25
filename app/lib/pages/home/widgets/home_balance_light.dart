// The dark surface with a blue light in its top corner that Home's balance card and the balance
// sheet's Omi Pro example share, and the glowing bar on the card.

import 'package:flutter/material.dart';

import 'package:omi/ui/ui.dart';

/// The light on [OmiLit.surface]. [strength] is the light's opacity, [reach] its size as a share of the box; at 0 the
/// light is out and the surface flat.
Gradient? homeBalanceLight(double strength, {required Size reach}) => strength <= 0
    ? null
    : RadialGradient(
        center: _Ellipse.center,
        radius: 1,
        transform: _Ellipse(reach),
        colors: [
          Color.alphaBlend(OmiLit.light.withValues(alpha: strength), OmiLit.surface),
          Color.alphaBlend(OmiLit.lightEdge.withValues(alpha: strength * 0.8), OmiLit.surface),
          OmiLit.surface,
        ],
        stops: const [0, 0.42, 0.82],
      );

/// Stretches a circular gradient, whose radius is the box's shorter side, to [reach] times the box.
class _Ellipse extends GradientTransform {
  const _Ellipse(this.reach);

  /// 88% across, on the top edge.
  static const center = AlignmentDirectional(0.76, -1);

  final Size reach;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final at = center.resolve(textDirection).withinRect(bounds);
    final side = bounds.shortestSide;
    return Matrix4.identity()
      ..translateByDouble(at.dx, at.dy, 0, 1)
      ..scaleByDouble(reach.width * bounds.width / side, reach.height * bounds.height / side, 1, 1)
      ..translateByDouble(-at.dx, -at.dy, 0, 1);
  }

  @override
  bool operator ==(Object other) => other is _Ellipse && other.reach == reach;

  @override
  int get hashCode => reach.hashCode;
}

/// The share left as a glowing bar on the lit surface; at 0 only the track is left.
class HomeBalanceLitBar extends StatelessWidget {
  const HomeBalanceLitBar({super.key, required this.fraction, required this.low});

  final double fraction;
  final bool low;

  static const _height = 6.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: DecoratedBox(
          decoration: const BoxDecoration(color: OmiLit.meterTrack, borderRadius: OmiRadius.pillAll),
          child: SizedBox(
            height: _height,
            child: fraction <= 0
                ? null
                : FractionallySizedBox(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: fraction,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: OmiRadius.pillAll,
                        gradient: LinearGradient(
                          begin: AlignmentDirectional.centerStart,
                          end: AlignmentDirectional.centerEnd,
                          colors: low ? OmiLit.meterWarning : OmiLit.meter,
                        ),
                        boxShadow: [
                          BoxShadow(color: low ? OmiLit.meterWarningGlow : OmiLit.meterGlow, blurRadius: 12),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      );
}
