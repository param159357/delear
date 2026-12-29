import 'package:flutter/material.dart';

import '../core/design.dart';
import '../core/edit.dart';
import '../core/models.dart';
import '../data/app.dart';
import '../data/own_items.dart';
import 'capture_page.dart';
import 'editor.dart';
import 'finishes.dart';
import 'length_field.dart';
import 'theme.dart';

/// What can be done with the selected thing. The same under the 2D plan and the 3D view.
class EditPanel extends StatelessWidget {
  const EditPanel({super.key, required this.editor, required this.app, this.hint = 'Tap a room, wall, door, window or furniture.'});
  final Editor editor;
  final App app;
  final String hint;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: editor,
        builder: (context, _) {
          final (title, detail, tools) = _content(context);
          return Material(
            color: Colors.white,
            child: SafeArea(
              top: false,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Divider(height: 1, color: line),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: Row(children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(text: title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15), children: [
                          if (detail.isNotEmpty) TextSpan(text: '   $detail', style: const TextStyle(fontWeight: FontWeight.w400, fontSize: 14)),
                        ]),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ]),
                ),
                SizedBox(
                  height: 76,
                  child: ListView(
                    // A new selection starts from its first tool again.
                    key: ValueKey('$title${editor.pick.runtimeType}'),
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    children: tools,
                  ),
                ),
              ]),
            ),
          );
        },
      );

  Unit get _unit => app.store.unit;
  String _by(double w, double d) => '${length(w, unit: _unit)} × ${length(d, unit: _unit)}';

  (String, String, List<Widget>) _content(BuildContext context) {
    void tell(String text) => ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    void check(bool done, String why) {
      if (!done) tell(why);
    }

    final plan = editor.plan, level = editor.level;
    switch (editor.pick) {
      case ItemPick(:final item):
        void place(double dx, double dy) {
          final to = item.moved(item.x + dx, item.y + dy);
          check(editor.apply(placeFurniture(plan, level, item, to), pick: ItemPick(to)), 'Something is in the way.');
        }
        final own = app.own.byId(item.photo ?? '');
        final name = own?.name ?? (catalogue.where((c) => c.$2 == item.type && c.$3 == item.w).firstOrNull ?? catalogue.where((c) => c.$2 == item.type).firstOrNull)?.$1 ?? 'Furniture';
        return (name, _by(item.w, item.d), [
          Tool(Icons.rotate_right, 'Turn', () {
            final to = turned(editor.floor, item);
            check(to != null && editor.apply(placeFurniture(plan, level, item, to), pick: ItemPick(to)), 'There is no room to turn this here.');
          }),
          Tool(Icons.delete_outline, 'Remove', () => editor.apply(removeFurniture(plan, level, item))),
          if (item.type != 'photo' && item.type != 'art')
            Tool(Icons.palette_outlined, 'Colour', () async {
              final c = await chooseColour(context, app);
              if (c == null) return;
              final to = item.painted(c.isEmpty ? null : c);
              editor.apply(changeFurniture(plan, level, item, to), pick: ItemPick(to));
            }),
          Tool(Icons.straighten, 'Size', () async {
            final v = await askLengths(context, 'Size of $name', _unit, [('Width', item.w), if (item.type != 'art') ('Depth', item.d), if (item.h != null) ('Height', item.h!)]);
            if (v == null) return;
            final w = v[0].clamp(.5, 20.0), d = item.type == 'art' ? item.d : v[1].clamp(.3, 20.0);
            final to = Furniture(item.type, item.x, item.y, w, d, item.turn, color: item.color, photo: item.photo, h: item.h == null ? null : v.last.clamp(.3, 9.0));
            check(editor.apply(changeFurniture(plan, level, item, to), pick: ItemPick(to)), 'That size does not fit here.');
          }),
          if (item.type != 'art') _Arrows(place),
        ]);

      case RoomPick(:final id):
        final r = editor.floor.room(id)!;
        final stairs = r.type == RoomType.stair;
        Future<void> cover(bool walls) async {
          final c = await chooseSurface(context, app, walls: walls, room: r.name);
          if (c != null) editor.apply(coverRoom(plan, level, id, walls: walls, surface: c.surface, everywhere: c.everywhere));
        }
        return (r.name, _by(r.w - .5, r.d - .5), [
          Tool(Icons.format_paint_outlined, 'Wall colour', () => cover(true)),
          Tool(Icons.grid_on, 'Floor tiles', () => cover(false)),
          if (!stairs) Tool(Icons.chair_outlined, 'Furniture', () => addItem(context, room: r)),
          Tool(Icons.straighten, 'Size', () async {
            final v = await askLengths(context, 'Inside size of ${r.name}', _unit, [('Width', r.w - .5), ('Depth', r.d - .5)]);
            if (v == null) return;
            final w = exact(v[0] + .5), d = exact(v[1] + .5);
            // Grows to the right and front, or the other way when that is blocked.
            HomePlan? next;
            for (final (x, y) in [(r.x, r.y), (r.right - w, r.y), (r.x, r.front - d), (r.right - w, r.front - d)]) {
              next ??= resizeRoom(plan, level, id, x, y, w, d);
            }
            check(editor.apply(next), 'That size does not fit. Make space beside the room first.');
          }),
          _Arrows((dx, dy) => check(editor.apply(moveRoom(plan, level, id, r.x + dx, r.y + dy)), 'Another room is in the way. Make space first, or swap the two rooms.')),
          if (!stairs) ...[
            Tool(Icons.swap_horiz, 'Swap', () async {
              final others = [for (final o in editor.floor.rooms) if (o.id != id && o.type != RoomType.stair) o];
              final o = await _choose(context, 'Swap ${r.name} with', [for (final o in others) (o, o.name)]);
              if (o != null) editor.apply(swapRooms(plan, level, id, o.id), pick: RoomPick(id));
            }),
            Tool(Icons.vertical_split_outlined, 'Split', () => check(editor.apply(splitRoom(plan, level, id)?.$1), 'This room is too small to split.')),
            Tool(Icons.category_outlined, 'Use as', () async {
              final t = await _choose(context, 'Use ${r.name} as', [for (final t in RoomType.values) if (t != RoomType.stair && t != r.type) (t, t.label)]);
              if (t != null) editor.apply(retypeRoom(plan, level, id, t));
            }),
          ],
          Tool(Icons.edit_outlined, 'Rename', () async {
            final field = TextEditingController(text: r.name);
            final name = await showDialog<String>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Name of the room'),
                content: TextField(controller: field, autofocus: true, maxLength: 24, textCapitalization: TextCapitalization.sentences),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
                  FilledButton(onPressed: () => Navigator.pop(c, field.text.trim()), child: const Text('Save')),
                ],
              ),
            );
            if (name != null && name.isNotEmpty) editor.apply(renameRoom(plan, level, id, name));
          }),
          Tool(Icons.delete_outline, 'Remove', () => editor.apply(removeRoom(plan, level, id))),
        ]);

      case WallPick(:final wall, open: true):
        return ('Open between rooms', length(wall.length, unit: _unit), [
          Tool(Icons.add_box_outlined, 'Build wall', () => editor.apply(setWall(plan, level, wall.a, wall.b, true))),
        ]);

      case WallPick(:final wall, :final side):
        void cut(OpeningKind kind) {
          final done = addOpening(plan, level, wall, kind, wall.length / 2);
          if (done == null) return tell('There is no space left in this wall.');
          final w = done.$1.floors[level].walls.where((w) => sameWall(w, wall)).first;
          editor.apply(done.$1, pick: OpeningPick(w, done.$2));
        }
        final outer = wall.a == null || wall.b == null, room = editor.floor.room(side) ?? editor.floor.room(wall.a) ?? editor.floor.room(wall.b);
        return (wall.kind == WallKind.rail ? 'Railing' : outer ? 'Outer wall' : 'Wall', length(wall.length, unit: _unit), [
          if (wall.kind != WallKind.rail) ...[
            if (room != null)
              Tool(Icons.format_paint_outlined, 'Colour', () async {
                final c = await chooseSurface(context, app, walls: true, room: room.name);
                if (c != null) editor.apply(coverRoom(plan, level, room.id, walls: true, surface: c.surface, everywhere: c.everywhere));
              }),
            Tool(Icons.sensor_door_outlined, 'Add door', () => cut(OpeningKind.door)),
            Tool(Icons.window_outlined, 'Add window', () => cut(OpeningKind.window)),
            if (!outer) Tool(Icons.crop_free, 'Add opening', () => cut(OpeningKind.archway)),
            if (level == 0) Tool(Icons.door_front_door_outlined, 'Main door', () => cut(OpeningKind.entrance)),
          ],
          _Arrows.along(!wall.vertical, (by) => check(editor.nudgeWall(wall, by), 'The wall cannot move further this way.')),
          if (!outer && wall.kind != WallKind.rail) Tool(Icons.delete_outline, 'Take out', () => editor.apply(setWall(plan, level, wall.a, wall.b, false))),
        ]);

      case OpeningPick(:final wall, :final opening):
        final p = editor.pick! as OpeningPick, o = opening;
        void size(double by) => check(editor.replaceOpening(p, o.at(o.from - by / 2, o.to + by / 2)), 'There is no more space in this wall.');
        return (openingName(o.kind), length(o.width, unit: _unit), [
          _Arrows.along(wall.vertical, (by) => check(editor.nudgeOpening(p, by), 'It cannot move further this way.')),
          Tool(Icons.unfold_less, 'Narrower', o.width > 1.9 ? () => size(-.5) : null),
          Tool(Icons.unfold_more, 'Wider', () => size(.5)),
          Tool(Icons.straighten, 'Size', () async {
            final window = o.kind == OpeningKind.window;
            final v = await askLengths(context, 'Size of the ${openingName(o.kind).toLowerCase()}', _unit, [('Width', o.width), ('Height', o.head - o.sill), if (window) ('Above floor', o.sill)]);
            if (v == null) return;
            final sill = window ? v[2] : 0.0, mid = (o.from + o.to) / 2;
            check(editor.replaceOpening(p, Opening(o.kind, mid - v[0] / 2, mid + v[0] / 2, sill, sill + v[1])), 'That size does not fit in this wall.');
          }),
          Tool(Icons.sync_alt, 'Change', () async {
            final k = await _choose(context, 'Make this a', [for (final k in OpeningKind.values) if (k != o.kind && k != OpeningKind.entrance) (k, openingName(k))]);
            if (k == null) return;
            final sill = k == OpeningKind.window ? 2.5 : 0.0;
            editor.replaceOpening(p, Opening(k, o.from, o.to, sill, k == OpeningKind.archway ? 7.5 : 7));
          }),
          Tool(Icons.delete_outline, 'Remove', () => editor.apply(changeOpening(plan, level, wall, o, null))),
        ]);

      case null:
        final empty = editor.floor.rooms.isEmpty;
        return (empty ? 'Start with a room' : hint, '', [
          Tool(Icons.add_home_outlined, 'Add room', () => _addRoom(context)),
          if (!empty) Tool(Icons.chair_outlined, 'Furniture', () => addItem(context)),
          if (!plan.brief.isFlat && plan.floors.length < 3 && plan.floors.last.rooms.isNotEmpty)
            Tool(Icons.layers_outlined, 'Add floor', () async {
              final copy = await _choose(context, 'New floor on top', const [(true, 'Copy the rooms below'), (false, 'Start empty, with stairs')]);
              if (copy == null) return;
              final done = editor.apply(addFloor(plan, copy: copy));
              check(done, 'There is no space for stairs. Make about 7 by 11 ft free first.');
              if (done) editor.level = editor.plan.floors.length - 1;
            }),
          if (plan.floors.length > 1)
            Tool(Icons.layers_clear_outlined, 'Remove floor', () => editor.apply(removeTopFloor(plan))),
        ]);
    }
  }

  Future<void> _addRoom(BuildContext context) async {
    final hasStairs = editor.plan.floors.any((f) => f.ofType(RoomType.stair) != null);
    final t = await _choose(context, 'Which room?', [
      for (final t in RoomType.values)
        if (t != RoomType.stair || !editor.plan.brief.isFlat && !hasStairs) (t, t.label),
    ]);
    if (t == null || !context.mounted) return;
    final done = addRoom(editor.plan, editor.level, t);
    if (done == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No free space for a ${t.label.toLowerCase()}. Make another room smaller first.')));
      return;
    }
    editor.apply(done.$1, pick: RoomPick(done.$2));
  }

  /// Offers furniture for a room, the owner's own pieces first.
  Future<void> addItem(BuildContext context, {Room? room}) async {
    final rooms = [for (final r in editor.floor.rooms) if (r.type != RoomType.stair) r];
    if (rooms.isEmpty) return;
    var into = room ?? editor.floor.heart ?? rooms.first;
    if (!rooms.contains(into)) into = rooms.first;
    final item = await showModalBottomSheet<OwnItem>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(c).height * .75,
            child: ListView(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Wrap(spacing: 8, children: [
                  for (final r in rooms) ChoiceChip(label: Text(r.name), selected: r == into, onSelected: (_) => set(() => into = r)),
                ]),
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined, color: ink),
                title: const Text('Add from a photo', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Photograph a piece you own or want to buy'),
                onTap: () async {
                  final made = await Navigator.push(c, MaterialPageRoute<OwnItem>(builder: (_) => CapturePage(app: app, kind: OwnKind.piece)));
                  if (made != null && c.mounted) Navigator.pop(c, made);
                },
              ),
              for (final i in app.own.of(OwnKind.piece))
                ListTile(
                  leading: SizedBox(width: 44, height: 44, child: OwnPicture(app, i.id, fit: BoxFit.contain)),
                  title: Text(i.name),
                  subtitle: Text(_by(i.w, i.d)),
                  trailing: IconButton(
                    tooltip: 'Remove ${i.name} from the list',
                    icon: const Icon(Icons.close),
                    onPressed: () async {
                      await app.own.remove(i);
                      set(() {});
                    },
                  ),
                  onTap: () => Navigator.pop(c, i),
                ),
              const Divider(color: line),
              for (final (label, type, w, d) in catalogue)
                ListTile(
                  title: Text(label),
                  subtitle: type == 'art' ? null : Text(_by(w, d)),
                  trailing: const Icon(Icons.add),
                  onTap: () => Navigator.pop(c, OwnItem(id: '', kind: OwnKind.piece, name: label, type: type, w: w, d: d)),
                ),
            ]),
          ),
        ),
      ),
    );
    if (item == null || !context.mounted) return;
    final shown = item.type == 'photo';
    final done = addFurniture(editor.plan, editor.level, into, item.type, item.w, item.d, photo: shown ? item.id : null, h: shown ? item.h : null, color: item.color);
    if (done == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No free space for this in ${into.name}. Move or remove something first.')));
      return;
    }
    editor.apply(done.$1, pick: ItemPick(done.$2));
  }
}

String openingName(OpeningKind k) => switch (k) {
      OpeningKind.window => 'Window',
      OpeningKind.slider => 'Sliding glass door',
      OpeningKind.archway => 'Open doorway',
      OpeningKind.entrance => 'Main door',
      OpeningKind.door => 'Door',
    };

/// One button of the panel: a picture over a word.
class Tool extends StatelessWidget {
  const Tool(this.icon, this.label, this.onTap, {super.key});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(66, 60), padding: const EdgeInsets.symmetric(horizontal: 8)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 24), const SizedBox(height: 5), Text(label, style: const TextStyle(fontSize: 12))]),
      );
}

/// Small steps of half a foot, up, down, left and right on the plan.
class _Arrows extends StatelessWidget {
  const _Arrows(this.onMove) : upDown = true, leftRight = true;
  _Arrows.along(bool vertical, void Function(double by) move)
      : upDown = vertical,
        leftRight = !vertical,
        onMove = ((dx, dy) => move(dx + dy));
  final void Function(double dx, double dy) onMove;
  final bool upDown, leftRight;

  @override
  Widget build(BuildContext context) {
    Widget arrow(IconData i, String tip, double dx, double dy) => IconButton(tooltip: tip, icon: Icon(i), color: ink, onPressed: () => onMove(dx, dy));
    return Row(children: [
      if (leftRight) ...[arrow(Icons.arrow_back, 'Move left', -.5, 0), arrow(Icons.arrow_forward, 'Move right', .5, 0)],
      if (upDown) ...[arrow(Icons.arrow_upward, 'Move back', 0, -.5), arrow(Icons.arrow_downward, 'Move to front', 0, .5)],
    ]);
  }
}

Future<T?> _choose<T>(BuildContext context, String title, List<(T, String)> options) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * .7),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Wrap(spacing: 10, runSpacing: 6, children: [for (final (v, label) in options) ActionChip(label: Text(label), onPressed: () => Navigator.pop(c, v))]),
            ]),
          ),
        ),
      ),
    );

/// Asks for some lengths, in the owner's unit. Null when cancelled or left empty.
Future<List<double>?> askLengths(BuildContext context, String title, Unit unit, List<(String, double)> now) {
  final fields = [for (final (_, v) in now) LengthController(v)];
  return showDialog<List<double>>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, (label, _)) in now.indexed) Padding(padding: const EdgeInsets.only(top: 12), child: LengthField(controller: fields[i], label: label, unit: unit)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final v = [for (final f in fields) ?f.feet];
            Navigator.pop(c, v.length == fields.length ? v : null);
          },
          child: const Text('Set'),
        ),
      ],
    ),
  );
}
