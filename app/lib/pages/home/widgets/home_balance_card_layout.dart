// Lays out Home's balance card between its thin form and its full form, so that shrinking moves the
// same number and bar instead of swapping one card for another.

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'package:omi/ui/ui.dart';

enum HomeBalanceCardPart { minutes, upgrade, bar, detail }

/// Thin ([expansion] 0): the minutes, then the bar beside them. Full ([expansion] 1): the minutes and
/// Upgrade, the bar under them, then the detail line. The caller fades and clips what the thin form drops.
class HomeBalanceCardLayout extends SlottedMultiChildRenderObjectWidget<HomeBalanceCardPart, RenderBox> {
  const HomeBalanceCardLayout({
    super.key,
    required this.expansion,
    required this.minutes,
    required this.bar,
    this.upgrade,
    this.detail,
  });

  final double expansion;
  final Widget minutes;
  final Widget bar;

  /// Null once the card is thin.
  final Widget? upgrade;
  final Widget? detail;

  @override
  Iterable<HomeBalanceCardPart> get slots => HomeBalanceCardPart.values;

  @override
  Widget? childForSlot(HomeBalanceCardPart slot) => switch (slot) {
        HomeBalanceCardPart.minutes => minutes,
        HomeBalanceCardPart.upgrade => upgrade,
        HomeBalanceCardPart.bar => bar,
        HomeBalanceCardPart.detail => detail,
      };

  @override
  SlottedContainerRenderObjectMixin<HomeBalanceCardPart, RenderBox> createRenderObject(BuildContext context) =>
      _RenderHomeBalanceCard(expansion, Directionality.of(context));

  @override
  void updateRenderObject(
    BuildContext context,
    SlottedContainerRenderObjectMixin<HomeBalanceCardPart, RenderBox> renderObject,
  ) =>
      (renderObject as _RenderHomeBalanceCard)
        ..expansion = expansion
        ..textDirection = Directionality.of(context);
}

class _RenderHomeBalanceCard extends RenderBox with SlottedContainerRenderObjectMixin<HomeBalanceCardPart, RenderBox> {
  _RenderHomeBalanceCard(this._expansion, this._textDirection);

  static const _beside = 14.0;
  static const _underLine = OmiSpacing.sm;
  static const _underBar = 10.0;
  static const _barEnd = OmiSpacing.xxs;

  double _expansion;
  set expansion(double value) {
    if (value == _expansion) return;
    _expansion = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  /// Sizes every child with [layout] and returns the card's size; [place] gets each child's start and top.
  Size _arrange(
    BoxConstraints constraints,
    Size Function(RenderBox child, BoxConstraints constraints) layout, {
    void Function(RenderBox child, double start, double top, Size size)? place,
  }) {
    final width = constraints.maxWidth;
    final loose = BoxConstraints(maxWidth: width);
    Size sized(HomeBalanceCardPart part, BoxConstraints constraints) {
      final child = childForSlot(part);
      return child == null ? Size.zero : layout(child, constraints);
    }

    double at(double thin, double full) => lerpDouble(thin, full, _expansion)!;

    // The bar clears the minutes before it rises beside them.
    double across(double thin, double full) => lerpDouble(thin, full, const Interval(0.4, 1).transform(_expansion))!;

    final minutes = sized(HomeBalanceCardPart.minutes, loose);
    final upgrade = sized(HomeBalanceCardPart.upgrade, loose);
    final barWidth =
        across(math.max(0, width - minutes.width - _beside), math.max(0, width - _barEnd)).clamp(0.0, width);
    final bar = sized(HomeBalanceCardPart.bar, BoxConstraints.tightFor(width: barWidth));
    final detail = sized(HomeBalanceCardPart.detail, BoxConstraints.tightFor(width: math.max(0, width - _barEnd)));

    // Large text: Upgrade drops below the minutes.
    final beside = minutes.width + OmiSpacing.sm + upgrade.width <= width;
    final line = beside ? math.max(minutes.height, upgrade.height) : minutes.height + upgrade.height;
    final barTop = line + _underLine;
    final detailTop = barTop + bar.height + _underBar;
    final thin = math.max(minutes.height, bar.height);
    final height = at(thin, detailTop + detail.height);

    if (place != null) {
      void put(HomeBalanceCardPart part, double start, double top, Size size) {
        final child = childForSlot(part);
        if (child != null) place(child, start, top, size);
      }

      put(HomeBalanceCardPart.minutes, 0, at((thin - minutes.height) / 2, beside ? (line - minutes.height) / 2 : 0),
          minutes);
      put(HomeBalanceCardPart.upgrade, beside ? width - upgrade.width : 0,
          beside ? (line - upgrade.height) / 2 : minutes.height, upgrade);
      put(HomeBalanceCardPart.bar, across(width - barWidth, 0), at((thin - bar.height) / 2, barTop), bar);
      put(HomeBalanceCardPart.detail, 0, detailTop, detail);
    }
    return constraints.constrain(Size(width, height));
  }

  @override
  void performLayout() {
    size = _arrange(
      constraints,
      (child, constraints) {
        child.layout(constraints, parentUsesSize: true);
        return child.size;
      },
      place: (child, start, top, size) => (child.parentData! as BoxParentData).offset = Offset(
        _textDirection == TextDirection.ltr ? start : constraints.maxWidth - start - size.width,
        top,
      ),
    );
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _arrange(constraints, (child, constraints) => child.getDryLayout(constraints));

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in children) {
      context.paintChild(child, offset + (child.parentData! as BoxParentData).offset);
    }
  }

  // The card around it is one button, so nothing inside takes a tap.
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => false;
}
