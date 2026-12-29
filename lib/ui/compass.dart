import 'package:flutter/material.dart';

import '../core/models.dart';
import 'theme.dart';

/// All eight directions laid out as on a compass, north at the top.
class CompassPicker extends StatelessWidget {
  const CompassPicker({super.key, required this.facing, required this.onChanged});
  final Facing facing;
  final ValueChanged<Facing> onChanged;

  static const _rows = [
    [Facing.northWest, Facing.north, Facing.northEast],
    [Facing.west, null, Facing.east],
    [Facing.southWest, Facing.south, Facing.southEast],
  ];

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final (i, row) in _rows.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          Row(children: [
            for (final (n, f) in row.indexed) ...[
              if (n > 0) const SizedBox(width: 8),
              Expanded(child: f == null ? _Needle(facing) : _Direction(f, f == facing, () => onChanged(f))),
            ],
          ]),
        ],
      ]);
}

class _Direction extends StatelessWidget {
  const _Direction(this.facing, this.on, this.onTap);
  final Facing facing;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? ink : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: on ? ink : line)),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 52,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text(facing.label, style: TextStyle(fontWeight: FontWeight.w600, color: on ? Colors.white : ink))),
                ),
              ),
            ),
          ),
        ),
      );
}

class _Needle extends StatelessWidget {
  const _Needle(this.facing);
  final Facing facing;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 52,
        child: Center(
          child: TweenAnimationBuilder(
            tween: Tween<double>(end: facing.degrees / 360),
            duration: const Duration(milliseconds: 250),
            builder: (_, turn, child) => Transform.rotate(angle: turn * 6.28318, child: child),
            child: const Icon(Icons.navigation, color: sun, size: 34),
          ),
        ),
      );
}
