import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// غلاف يتيح وضع زر عائم قابل للسحب والنقل الفوري باللمس أو الماوس إلى أي مكان على الشاشة
/// مع حفظ آخر موضع اختاره المستخدم تلقائياً على جهازه
class DraggableFabOverlay extends StatefulWidget {
  final Widget child;
  final bool showButton;
  final String storageKey;
  final VoidCallback onPressed;
  final String label;
  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final double defaultRelX;
  final double defaultRelY;

  const DraggableFabOverlay({
    super.key,
    required this.child,
    required this.showButton,
    required this.storageKey,
    required this.onPressed,
    required this.label,
    required this.icon,
    required this.backgroundColor,
    this.foregroundColor = Colors.white,
    this.defaultRelX = 0.0,
    this.defaultRelY = 1.0,
  });

  @override
  State<DraggableFabOverlay> createState() => _DraggableFabOverlayState();
}

class _DraggableFabOverlayState extends State<DraggableFabOverlay> {
  final GlobalKey _fabKey = GlobalKey();
  // Relative position (0.0..1.0) inside available bounds so it adapts cleanly across screen sizes
  double? _relX;
  double? _relY;
  bool _isDragging = false;
  bool _movedBeyondTap = false;
  double _totalMoveDist = 0.0;
  double _fabWidth = 195;
  double _fabHeight = 48;

  @override
  void initState() {
    super.initState();
    _loadSavedPosition();
  }

  Future<void> _loadSavedPosition() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rx = prefs.getDouble('eg_fab_x_${widget.storageKey}');
      final ry = prefs.getDouble('eg_fab_y_${widget.storageKey}');
      if (rx != null && ry != null && mounted) {
        setState(() {
          _relX = rx.clamp(0.0, 1.0);
          _relY = ry.clamp(0.0, 1.0);
        });
      }
    } catch (_) {}
  }

  Future<void> _savePosition(double rx, double ry) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('eg_fab_x_${widget.storageKey}', rx.clamp(0.0, 1.0));
      await prefs.setDouble('eg_fab_y_${widget.storageKey}', ry.clamp(0.0, 1.0));
    } catch (_) {}
  }

  void _measureFab() {
    final renderBox = _fabKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox != null && renderBox.hasSize) {
      _fabWidth = renderBox.size.width;
      _fabHeight = renderBox.size.height;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.showButton) return widget.child;

    return LayoutBuilder(
      builder: (context, constraints) {
        const double margin = 12.0;
        final double maxW = constraints.maxWidth;
        final double maxH = constraints.maxHeight;

        final double availW = (maxW - _fabWidth - margin * 2).clamp(1.0, double.infinity);
        final double availH = (maxH - _fabHeight - margin * 2).clamp(1.0, double.infinity);

        final double currentRelX = _relX ?? widget.defaultRelX;
        final double currentRelY = _relY ?? widget.defaultRelY;

        final double leftPos = (margin + currentRelX * availW).clamp(margin, (maxW - _fabWidth - margin).clamp(margin, maxW));
        final double topPos = (margin + currentRelY * availH).clamp(margin, (maxH - _fabHeight - margin).clamp(margin, maxH));

        WidgetsBinding.instance.addPostFrameCallback((_) {
          final prevW = _fabWidth;
          final prevH = _fabHeight;
          _measureFab();
          if ((_fabWidth - prevW).abs() > 2 || (_fabHeight - prevH).abs() > 2) {
            if (mounted) setState(() {});
          }
        });

        return Stack(
          clipBehavior: Clip.none,
          children: [
            widget.child,
            Positioned(
              left: leftPos,
              top: topPos,
              child: MouseRegion(
                cursor: _isDragging ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) {
                    _measureFab();
                    _totalMoveDist = 0.0;
                    _movedBeyondTap = false;
                  },
                  onPointerMove: (event) {
                    _totalMoveDist += event.delta.distance;
                    if (_totalMoveDist >= 6.0) {
                      final newLeft = (leftPos + event.delta.dx).clamp(margin, (maxW - _fabWidth - margin).clamp(margin, maxW));
                      final newTop = (topPos + event.delta.dy).clamp(margin, (maxH - _fabHeight - margin).clamp(margin, maxH));
                      setState(() {
                        _isDragging = true;
                        _movedBeyondTap = true;
                        _relX = ((newLeft - margin) / availW).clamp(0.0, 1.0);
                        _relY = ((newTop - margin) / availH).clamp(0.0, 1.0);
                      });
                    }
                  },
                  onPointerUp: (_) {
                    final wasDrag = _movedBeyondTap;
                    setState(() {
                      _isDragging = false;
                      _movedBeyondTap = false;
                    });
                    if (wasDrag) {
                      if (_relX != null && _relY != null) {
                        _savePosition(_relX!, _relY!);
                      }
                    } else {
                      widget.onPressed();
                    }
                  },
                  onPointerCancel: (_) {
                    setState(() {
                      _isDragging = false;
                      _movedBeyondTap = false;
                    });
                  },
                  child: AnimatedScale(
                    scale: _isDragging ? 1.06 : 1.0,
                    duration: const Duration(milliseconds: 100),
                    child: Material(
                      key: _fabKey,
                      color: widget.backgroundColor,
                      elevation: _isDragging ? 14 : 6,
                      shadowColor: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(28),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: _isDragging ? 0.9 : 0.3),
                            width: _isDragging ? 2 : 1.2,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.drag_indicator_rounded,
                              color: widget.foregroundColor.withValues(alpha: 0.85),
                              size: 18,
                            ),
                            const SizedBox(width: 4),
                            Icon(widget.icon, color: widget.foregroundColor, size: 19),
                            const SizedBox(width: 6),
                            Text(
                              widget.label,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: widget.foregroundColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
