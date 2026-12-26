// SPDX-License-Identifier: GPL-3.0-only
// FlClash 0.9.7 lib/views/dashboard/flow_layout.dart, adapted 2026-12-27.
// Copyright the FlClash contributors. See assets/licenses/flclash.txt.
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'edit.dart';
import '../../data/proxy_layout.dart';

class DashboardRowHeights {
  const DashboardRowHeights({required this.compact, required this.scale});

  final bool compact;
  final double scale;

  double of(ProxyCard card) =>
      scale *
      switch (card) {
        ProxyCard.status || ProxyCard.speed => compact ? 176.0 : 208.0,
        ProxyCard.mode ||
        ProxyCard.vpn ||
        ProxyCard.takeover => compact ? 56.0 : 64.0,
        ProxyCard.connections || ProxyCard.groups => compact ? 112.0 : 120.0,
        _ => compact ? 152.0 : 176.0,
      };

  // Header, inset and at least three visible connections.
  double get tableMinimum => (compact ? 188 : 196) * scale;
}

/// Where the saved cards go, measured from the start edge: one column of
/// them, or the rows of [proxyFlowRows], each as tall as its tallest card.
({Map<ProxyCard, Rect> rects, double height}) dashboardFlowLayout(
  Iterable<ProxyCard> widgets, {
  required double width,
  required double gap,
  required int columns,
  required double Function(ProxyCard widget) heightOf,
}) {
  final rects = <ProxyCard, Rect>{};
  final half = (width - gap) / 2;
  if (columns == 4) {
    // Only the four dashboard slots are draggable on the wide grid.
    final cell = (width - gap * 3) / 4;
    final height = widgets.map(heightOf).reduce(math.max);
    for (final (index, card) in widgets.indexed) {
      rects[card] = Rect.fromLTWH((cell + gap) * index, 0, cell, height);
    }
    return (rects: rects, height: height);
  }
  final rows = columns == 2
      ? proxyFlowRows(widgets)
      : [
          for (final widget in widgets) [widget],
        ];
  var top = 0.0;
  for (final row in rows) {
    final height = row.map(heightOf).reduce(math.max);
    if (columns == 1 || row.first.spansBothColumns) {
      rects[row.single] = Rect.fromLTWH(0, top, width, height);
    } else {
      rects[row.first] = Rect.fromLTWH(0, top, half, height);
      if (row.length == 2) {
        rects[row.last] = Rect.fromLTWH(half + gap, top, half, height);
      }
    }
    top += height + gap;
  }
  return (rects: rects, height: math.max(0, top - gap));
}

class _ParentData extends ContainerBoxParentData<RenderBox> {
  ProxyCard? card;
  Rect? from;
  Rect? to;

  /// Where the card was last drawn, from which it sets out for a new place.
  Rect? shown;
  double naturalHeight = 0;
}

class DashboardFlowChild extends ParentDataWidget<_ParentData> {
  const DashboardFlowChild({
    super.key,
    required this.card,
    required super.child,
  });

  final ProxyCard card;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as _ParentData;
    if (data.card != card) {
      data.card = card;
      renderObject.parent?.markNeedsLayout();
    }
  }

  @override
  Type get debugTypicalAncestorWidgetClass => DashboardFlowLayout;
}

double dashboardFlowBoxHeight(ProxyCard card, DashboardRowHeights heights) =>
    heights.of(card) + DashboardEditBadge.overhang;

class DashboardFlowLayout extends MultiChildRenderObjectWidget {
  const DashboardFlowLayout({
    super.key,
    required this.columns,
    required this.gap,
    required this.rowHeights,
    required this.moves,
    required this.move,
    required this.held,
    required this.heldFrom,
    required this.heldOffset,
    required this.raised,
    required super.children,
  });

  final int columns;
  final double gap;

  /// The heights of the grid's rows, or null for cards as tall as they are.
  final DashboardRowHeights? rowHeights;
  final int moves;
  final Animation<double> move;
  final ProxyCard? held;
  final Rect heldFrom;
  final ValueListenable<Offset> heldOffset;
  final ProxyCard? raised;

  @override
  RenderDashboardFlow createRenderObject(BuildContext context) {
    final flow = RenderDashboardFlow(move, heldOffset);
    updateRenderObject(context, flow);
    return flow;
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderDashboardFlow renderObject,
  ) {
    renderObject
      ..columns = columns
      ..gap = gap
      ..rowHeights = rowHeights
      ..moves = moves
      ..held = held
      ..heldFrom = heldFrom
      ..raised = raised
      ..textDirection = Directionality.of(context)
      ..markNeedsLayout();
  }
}

/// Lays the cards out by [dashboardFlowLayout] and, when the order changes,
/// draws each on its way from where it stood: the cards are placed as they
/// are painted, so only one that changes size is laid out again as it goes.
class RenderDashboardFlow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ParentData> {
  RenderDashboardFlow(this._move, this._heldOffset);

  final Animation<double> _move;
  final ValueListenable<Offset> _heldOffset;

  var columns = 1;
  var gap = 0.0;
  DashboardRowHeights? rowHeights;
  var moves = 0;
  ProxyCard? held;
  var heldFrom = Rect.zero;
  ProxyCard? raised;
  var textDirection = TextDirection.ltr;

  int? _laidMoves;
  var _fromHeight = 0.0;
  var _shownHeight = 0.0;

  /// The height the cards take once they have arrived.
  var targetHeight = 0.0;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ParentData) {
      child.parentData = _ParentData();
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _move.addListener(markNeedsLayout);
    _heldOffset.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _move.removeListener(markNeedsLayout);
    _heldOffset.removeListener(markNeedsPaint);
    super.detach();
  }

  _ParentData _dataOf(RenderBox child) => child.parentData! as _ParentData;

  RenderBox? _childOf(ProxyCard card) {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (_dataOf(child).card == card) {
        return child;
      }
    }
    return null;
  }

  /// An offset on screen as one from the start edge, and back.
  Offset fromStart(Offset offset) => textDirection == TextDirection.rtl
      ? Offset(-offset.dx, offset.dy)
      : offset;

  /// A rect measured from the start edge as one measured from the left.
  Rect visual(Rect rect) => textDirection == TextDirection.rtl
      ? Rect.fromLTWH(
          size.width - rect.right,
          rect.top,
          rect.width,
          rect.height,
        )
      : rect;

  Rect? targetOf(ProxyCard card) {
    final child = _childOf(card);
    return child == null ? null : _dataOf(child).to;
  }

  Rect? shownOf(ProxyCard card) {
    final child = _childOf(card);
    return child == null ? null : _dataOf(child).shown;
  }

  double heightOf(ProxyCard card) {
    final child = _childOf(card);
    return child == null ? 0 : _dataOf(child).naturalHeight;
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final rowHeights = this.rowHeights;
    final moving = _laidMoves != null && _laidMoves != moves;
    _laidMoves = moves;
    final t = _move.value;
    final children = <ProxyCard, RenderBox>{};
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = _dataOf(child);
      final card = data.card!;
      children[card] = child;
      final full = columns == 1 || (columns == 2 && card.spansBothColumns);
      final cell = full ? width : (width - (columns - 1) * gap) / columns;
      // Use upstream heights as minima. Localised labels, large text and
      // subscription details can legitimately take more than one line.
      child.layout(BoxConstraints.tightFor(width: cell), parentUsesSize: true);
      data.naturalHeight = rowHeights == null
          ? child.size.height
          : math.max(
              dashboardFlowBoxHeight(card, rowHeights),
              child.size.height,
            );
    }
    final layout = dashboardFlowLayout(
      children.keys,
      width: width,
      gap: gap,
      columns: columns,
      heightOf: (card) => _dataOf(children[card]!).naturalHeight,
    );
    for (final MapEntry(key: card, value: child) in children.entries) {
      final data = _dataOf(child);
      final target = layout.rects[card]!;
      if (moving) {
        data.from = data.shown ?? target;
      } else if (data.to != target) {
        data.from = target;
      }
      data.to = target;
      if (card != held) {
        data.shown = Rect.lerp(data.from, target, t);
      }
      if (rowHeights != null) {
        child.layout(
          BoxConstraints.tight(card == held ? heldFrom.size : data.shown!.size),
          parentUsesSize: true,
        );
      }
    }
    if (moving) {
      _fromHeight = _shownHeight;
    } else if (targetHeight != layout.height) {
      _fromHeight = layout.height;
    }
    targetHeight = layout.height;
    _shownHeight = lerpDouble(_fromHeight, targetHeight, t)!;
    size = constraints.constrain(Size(width, _shownHeight));
  }

  Offset _placeOf(RenderBox child) {
    final data = _dataOf(child);
    if (data.card == held) {
      data.shown = heldFrom.shift(fromStart(_heldOffset.value));
    }
    return visual(data.shown ?? Rect.zero).topLeft;
  }

  Iterable<RenderBox> get _paintOrder sync* {
    RenderBox? top;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (_dataOf(child).card == raised) {
        top = child;
      } else {
        yield child;
      }
    }
    if (top != null) {
      yield top;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in _paintOrder) {
      context.paintChild(child, offset + _placeOf(child));
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in _paintOrder.toList().reversed) {
      final hit = result.addWithPaintOffset(
        offset: _placeOf(child),
        position: position,
        hitTest: (result, position) =>
            child.hitTest(result, position: position),
      );
      if (hit) {
        return true;
      }
    }
    return false;
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final place = _placeOf(child);
    transform.translateByDouble(place.dx, place.dy, 0, 1);
  }
}
