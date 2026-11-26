import 'dart:async';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../core/design_system/components.dart';

class ZoomChartCard extends StatefulWidget {
  final String title;
  final Widget legend;
  final LineChartData data;
  final ValueChanged<bool> onInteraction;
  const ZoomChartCard({
    super.key,
    required this.title,
    required this.legend,
    required this.data,
    required this.onInteraction,
  });
  @override
  State<ZoomChartCard> createState() => _ZoomChartCardState();
}

class _ZoomChartCardState extends State<ZoomChartCard> {
  final controller = TransformationController();
  final tooltip = OverlayPortalController();
  Offset finger = Offset.zero;
  List<LineTooltipItem> tooltipItems = [];
  bool zoomed = false;
  Offset? origin;
  bool dragged = false;
  int? pointer;

  void handleTouch(FlTouchEvent event, LineTouchResponse? response) {
    widget.data.lineTouchData.touchCallback?.call(event, response);
    final spots = response?.lineBarSpots;
    if (!event.isInterestedForInteractions ||
        spots == null ||
        spots.isEmpty ||
        (zoomed && dragged)) {
      tooltip.hide();
      return;
    }
    final sorted = List<LineBarSpot>.of(spots)
      ..sort((a, b) => b.y.compareTo(a.y));
    setState(() {
      tooltipItems = widget.data.lineTouchData.touchTooltipData
          .getTooltipItems(sorted)
          .whereType<LineTooltipItem>()
          .toList();
    });
    if (tooltipItems.isEmpty) {
      tooltip.hide();
    } else {
      tooltip.show();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: tooltip,
    overlayChildBuilder: (context) {
      final overlay =
          Overlay.of(context).context.findRenderObject()! as RenderBox;
      final media = MediaQuery.of(context);
      return Positioned.fill(
        child: IgnorePointer(
          child: CustomSingleChildLayout(
            delegate: _TooltipPosition(
              overlay.globalToLocal(finger),
              media.viewPadding.top + 8,
              media.viewPadding.bottom + 8,
            ),
            child: Material(
              key: const ValueKey('chart-value-tooltip'),
              color: Colors.white,
              elevation: 6,
              borderRadius: BorderRadius.circular(10),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < tooltipItems.length; i++) ...[
                      if (i > 0) const SizedBox(height: 4),
                      Text.rich(
                        TextSpan(
                          text: tooltipItems[i].text,
                          style: tooltipItems[i].textStyle,
                          children: tooltipItems[i].children,
                        ),
                        textAlign: tooltipItems[i].textAlign,
                        textDirection: tooltipItems[i].textDirection,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
    child: GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    widget.legend,
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 52,
                height: 48,
                child: TextButton(
                  key: const ValueKey('chart-zoom-toggle'),
                  onPressed: () => setState(() {
                    tooltip.hide();
                    zoomed = !zoomed;
                    dragged = false;
                    controller.value = Matrix4.identity();
                  }),
                  child: Text(zoomed ? '1X' : '2X'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 270,
            child: LayoutBuilder(
              builder: (context, box) {
                if (zoomed && controller.value.getMaxScaleOnAxis() == 1) {
                  controller.value = Matrix4.diagonal3Values(2, 2, 1)
                    ..setTranslationRaw(
                      -box.maxWidth / 2,
                      -box.maxHeight / 2,
                      0,
                    );
                }
                return Listener(
                  onPointerDown: (event) {
                    finger = event.position;
                    if (zoomed && pointer == null) {
                      pointer = event.pointer;
                      origin = event.position;
                      dragged = false;
                      widget.onInteraction(true);
                    }
                  },
                onPointerHover: (event) => finger = event.position,
                  onPointerMove: (event) {
                    finger = event.position;
                    if (!zoomed || pointer != event.pointer || origin == null) {
                      return;
                    }
                    final movement = event.position - origin!;
                    if (!dragged && movement.distance < 8) return;
                    final delta = dragged ? event.delta : movement;
                    dragged = true;
                    tooltip.hide();
                    final translation = controller.value.getTranslation();
                    controller.value = Matrix4.diagonal3Values(2, 2, 1)
                      ..setTranslationRaw(
                        (translation.x + delta.dx)
                            .clamp(-box.maxWidth, 0)
                            .toDouble(),
                        (translation.y + delta.dy)
                            .clamp(-box.maxHeight, 0)
                            .toDouble(),
                        0,
                      );
                  },
                  onPointerUp: (event) {
                    tooltip.hide();
                    if (event.pointer == pointer) {
                      pointer = null;
                      origin = null;
                      scheduleMicrotask(() {
                        if (mounted) widget.onInteraction(false);
                      });
                    }
                  },
                  onPointerCancel: (event) {
                    tooltip.hide();
                    if (event.pointer == pointer) {
                      pointer = null;
                      origin = null;
                      scheduleMicrotask(() {
                        if (mounted) widget.onInteraction(false);
                      });
                    }
                  },
                  child: LineChart(
                    widget.data.copyWith(
                      lineTouchData: widget.data.lineTouchData.copyWith(
                        touchCallback: handleTouch,
                        touchTooltipData: LineTouchTooltipData(
                          // Keep native point indicators; render the bubble in
                          // the overlay so chart/card clipping cannot cover it.
                          getTooltipItems: (spots) =>
                              List<LineTooltipItem?>.filled(spots.length, null),
                        ),
                      ),
                    ),
                    duration: Duration.zero,
                    transformationConfig: FlTransformationConfig(
                      scaleAxis: zoomed ? FlScaleAxis.free : FlScaleAxis.none,
                      minScale: 1,
                      maxScale: 2,
                      scaleEnabled: false,
                      panEnabled: false,
                      transformationController: controller,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

/// Logical pixels: the gap stays 50 at both 1X and 2X. Screen edges take
/// precedence when the finger is too close to the status bar to fit above it.
class _TooltipPosition extends SingleChildLayoutDelegate {
  final Offset finger;
  final double top, bottom;
  _TooltipPosition(this.finger, this.top, this.bottom);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: (constraints.maxWidth - 16).clamp(0, 252),
        maxHeight: (finger.dy - 50 - top).clamp(
          48,
          constraints.maxHeight - top - bottom,
        ),
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    (finger.dx - childSize.width / 2).clamp(
      8,
      size.width - childSize.width - 8,
    ),
    (finger.dy - childSize.height - 50).clamp(
      top,
      size.height - bottom - childSize.height,
    ),
  );

  @override
  bool shouldRelayout(_TooltipPosition oldDelegate) =>
      finger != oldDelegate.finger ||
      top != oldDelegate.top ||
      bottom != oldDelegate.bottom;
}

/// Reads the lock synchronously, before the next UI frame. Prevents the outer
/// scrollable consuming even the first drag delta or starting a fling on release.
class ChartScrollPhysics extends ClampingScrollPhysics {
  final ValueNotifier<bool> locked;
  const ChartScrollPhysics(this.locked, {super.parent});
  @override
  ChartScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      ChartScrollPhysics(locked, parent: buildParent(ancestor));
  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) =>
      locked.value ? 0 : super.applyPhysicsToUserOffset(position, offset);
  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) =>
      locked.value ? null : super.createBallisticSimulation(position, velocity);
}
