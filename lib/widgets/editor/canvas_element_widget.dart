import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/element_model.dart';
import '../../state/editor_state.dart';
import '../../theme/app_colors.dart';
import 'element_renderer.dart';

class CanvasElementWidget extends StatefulWidget {
  final CanvasElement el;
  final bool selected;
  final double scale;
  final bool snapEnabled;
  final void Function(CanvasElement) onUpdate;
  final void Function(CanvasElement) onCommit;
  final void Function() onSelect;
  final void Function(List<SnapGuide>) onSnapGuides;
  final double canvasW;
  final double canvasH;
  final Map<String, dynamic>? previewRecord;
  final String? previewEntityName;

  const CanvasElementWidget({
    super.key,
    required this.el,
    required this.selected,
    required this.scale,
    required this.snapEnabled,
    required this.onUpdate,
    required this.onCommit,
    required this.onSelect,
    required this.onSnapGuides,
    required this.canvasW,
    required this.canvasH,
    this.previewRecord,
    this.previewEntityName,
  });

  @override
  State<CanvasElementWidget> createState() => _CanvasElementWidgetState();
}

/// How far the pointer moves before a press becomes a drag, in screen pixels.
const _dragSlop = 3.0;

/// Diameter of a resize handle, in screen pixels.
const _handleSize = 8.0;

/// The least of an element there is to take hold of, in screen pixels. A ruled
/// line is a pixel or two high.
const _minGrab = 8.0;

/// A press that moves or resizes the element, from pointer down to pointer up.
class _Gesture {
  _Gesture(this.pointer, this.from, this.el, {this.dx, this.dy});

  final int pointer;
  Offset from;

  /// The element as it was when it started to move.
  CanvasElement el;

  /// Which way a resize handle pulls: -1, 0 or 1. Null when moving.
  final double? dx, dy;

  /// The last thing drawn, or null until the pointer has left [_dragSlop].
  CanvasElement? moved;

  bool get resizes => dx != null;
}

class _CanvasElementWidgetState extends State<CanvasElementWidget> {
  bool _editing = false;
  final _textCtrl = TextEditingController();
  final _textFocus = FocusNode();
  _Gesture? _gesture;

  @override
  void initState() {
    super.initState();
    _textFocus.addListener(() {
      if (!_textFocus.hasFocus) _commitText();
    });
  }

  @override
  void dispose() {
    if (_gesture != null) _editorState.endElementDrag();
    final written = _written;
    if (written != null) {
      // The editor was left in the middle of it. The tree is locked here.
      final onCommit = widget.onCommit;
      Future.microtask(() => onCommit(written));
    }
    _textFocus.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  late final EditorState _editorState = context.read<EditorState>();

  CanvasElement get el => widget.el;

  double get elX => el.x ?? 0;
  double get elY => el.y ?? 0;
  double get elW => el.width ?? 120;
  double get elH => el.height ?? 80;

  @override
  Widget build(BuildContext context) {
    // Room around the element for what is taken hold of outside its edge. A
    // widget is only hit inside its own box, so without it the outer half of
    // every handle was dead.
    final handle = _handleSize / widget.scale;
    final edge = handle / 2;
    final grabX = ((_minGrab / widget.scale - elW) / 2).clamp(0.0, edge);
    final grabY = ((_minGrab / widget.scale - elH) / 2).clamp(0.0, edge);

    return Positioned(
      left: elX - edge,
      top: elY - edge,
      child: Transform.rotate(
        angle: el.rotation * 3.14159265358979 / 180,
        alignment: Alignment.topLeft,
        origin: Offset(edge, edge),
        child: GestureDetector(
          onTap: () {
            widget.onSelect();
          },
          onDoubleTap: el.type == 'text' && !_editing
              ? () {
                  _textCtrl.text = (el as TextElement).content;
                  setState(() => _editing = true);
                  // Autofocus yields to the canvas, which has the keyboard.
                  _textFocus.requestFocus();
                }
              : null,
          child: Listener(
            onPointerDown: _editing ? null : _onPointerDown,
            onPointerMove: _onPointerMove,
            onPointerUp: _onPointerEnd,
            onPointerCancel: _onPointerEnd,
            child: SizedBox(
              width: elW + 2 * edge,
              height: elH + 2 * edge,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: edge - grabX,
                    top: edge - grabY,
                    right: edge - grabX,
                    bottom: edge - grabY,
                    child: MouseRegion(
                      cursor: _editing
                          ? SystemMouseCursors.text
                          : SystemMouseCursors.move,
                    ),
                  ),
                  Positioned(
                    left: edge,
                    top: edge,
                    width: elW,
                    height: elH,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // Hover/selection outline
                        IgnorePointer(
                          child: Container(
                            width: elW,
                            height: elH,
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: widget.selected
                                    ? withAlpha(AppColors.foreground, 0.7)
                                    : withAlpha(AppColors.foreground, 0.2),
                                width: widget.selected ? 1.5 : 1,
                                style: widget.selected
                                    ? BorderStyle.solid
                                    : BorderStyle
                                        .none, // Hover uses CSS-like dashed
                              ),
                            ),
                          ),
                        ),
                        // Content. It draws its own opacity.
                        if (_editing && el is TextElement)
                          _buildEditingTextArea()
                        else
                          IgnorePointer(
                            child: ElementRenderer(
                              el: el,
                              record: widget.previewRecord,
                              entityName: widget.previewEntityName,
                              showTokenChips: widget.previewRecord == null,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (widget.selected && !_editing) ..._buildHandles(handle),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEditingTextArea() {
    final e = el as TextElement;
    return SizedBox(
      width: elW,
      height: elH,
      child: TextField(
        controller: _textCtrl,
        focusNode: _textFocus,
        maxLines: null,
        expands: true,
        style: textStyleFrom(e).copyWith(color: hexToFlutter(e.color)),
        textAlign: parseTextAlign(e.textAlign),
        decoration: const InputDecoration(
          border: InputBorder.none,
          contentPadding: EdgeInsets.zero,
          isDense: true,
        ),
        // Without it only a mouse press beside the text ends the writing.
        onTapOutside: (_) => _textFocus.unfocus(),
      ),
    );
  }

  void _commitText() {
    if (!_editing) return;
    final written = _written;
    if (written != null) widget.onCommit(written);
    setState(() => _editing = false);
  }

  /// The text with what is being written in it, or null when nothing is new.
  CanvasElement? get _written {
    final e = el;
    return _editing && e is TextElement && e.content != _textCtrl.text
        ? e.copyWith(content: _textCtrl.text)
        : null;
  }

  // ── Moving and resizing ─────────────────────────────────────────────────────
  //
  // A pointer's moves go to whatever was under it when it went down, so the
  // element listens itself. A listener put up on the press, in an overlay, hears
  // nothing until the next press.

  void _onPointerDown(PointerDownEvent e) {
    // A handle has already taken this press: it is inside this listener.
    if (e.buttons != 1 || _gesture != null) return;
    widget.onSelect();
    _begin(_Gesture(e.pointer, e.position, el));
  }

  void _begin(_Gesture gesture) {
    _gesture = gesture;
    // Tell workspace pan to stand down — this pointer is an element drag.
    // Child Listeners fire before parent, so this is set before the workspace
    // checks elementDragActive in its own onPointerDown handler.
    _editorState.startElementDrag();
  }

  void _onPointerMove(PointerMoveEvent e) {
    final g = _gesture;
    if (g == null || g.pointer != e.pointer) return;
    if (g.moved == null) {
      if ((e.position - g.from).distance < _dragSlop) return;
      // The press made a field in the side panel hand over what was written
      // there, after it had come here. Asked of the state, since it may not be
      // drawn yet.
      g.el = findNodeInTree(_editorState.elements, el.id) ?? el;
    }
    final moved = g.resizes ? _resized(g, e.position) : _dragged(g, e.position);
    g.moved = moved;
    widget.onUpdate(moved);
  }

  void _onPointerEnd(PointerEvent e) {
    final g = _gesture;
    if (g == null || g.pointer != e.pointer) return;
    _gesture = null;
    _editorState.endElementDrag();
    final moved = g.moved;
    if (moved == null) return; // a click, which changes nothing
    if (!g.resizes) widget.onSnapGuides([]);
    // Not [el]: the last move may not have been drawn yet.
    widget.onCommit(moved);
  }

  CanvasElement _dragged(_Gesture g, Offset position) {
    // Keep the document reachable — pan viewport when near edges.
    final panBefore = _editorState.panOffset;
    _editorState.autoPanForGlobalPointer(position);
    // Compensate so the dragged element stays under the cursor after pan.
    g.from += _editorState.panOffset - panBefore;

    final by = (position - g.from) / widget.scale;
    var nx = (g.el.x ?? 0) + by.dx;
    var ny = (g.el.y ?? 0) + by.dy;

    if (widget.snapEnabled) {
      final snapped = _editorState.computeSnap(
        x: nx,
        y: ny,
        width: elW,
        height: elH,
        id: el.id,
        canvasW: widget.canvasW,
        canvasH: widget.canvasH,
      );
      nx = snapped.x;
      ny = snapped.y;
      widget.onSnapGuides(snapped.guides);
    }
    return _withPos(g.el, nx.roundToDouble(), ny.roundToDouble());
  }

  CanvasElement _resized(_Gesture g, Offset position) {
    final by = (position - g.from) / widget.scale;
    final w = g.el.width ?? 120, h = g.el.height ?? 80;
    // Nothing is made smaller than 20 by hand, but a thin line that already is
    // stays as thin as it was.
    final nw = (w + by.dx * g.dx!).clamp(w < 20 ? 1.0 : 20.0, 9999.0);
    final nh = (h + by.dy * g.dy!).clamp(h < 20 ? 1.0 : 20.0, 9999.0);
    final nx = (g.el.x ?? 0) + (g.dx! < 0 ? w - nw : 0);
    final ny = (g.el.y ?? 0) + (g.dy! < 0 ? h - nh : 0);
    return _withGeom(g.el, nx.roundToDouble(), ny.roundToDouble(),
        nw.roundToDouble(), nh.roundToDouble());
  }

  /// The handles that have room: on a thin line only the two at its ends,
  /// where eight would lie on top of each other.
  List<Widget> _buildHandles(double size) {
    const handles = [
      (dx: -1.0, dy: -1.0, cursor: SystemMouseCursors.resizeUpLeft),
      (dx: 0.0, dy: -1.0, cursor: SystemMouseCursors.resizeUp),
      (dx: 1.0, dy: -1.0, cursor: SystemMouseCursors.resizeUpRight),
      (dx: 1.0, dy: 0.0, cursor: SystemMouseCursors.resizeRight),
      (dx: 0.0, dy: 1.0, cursor: SystemMouseCursors.resizeDown),
      (dx: -1.0, dy: 1.0, cursor: SystemMouseCursors.resizeDownLeft),
      (dx: -1.0, dy: 0.0, cursor: SystemMouseCursors.resizeLeft),
      (dx: 1.0, dy: 1.0, cursor: SystemMouseCursors.resizeDownRight),
    ];
    final thin = elH < 2 * size, narrow = elW < 2 * size;
    bool fits(({double dx, double dy, MouseCursor cursor}) h) {
      if (thin && narrow) return h.dx == 1 && h.dy == 1;
      if (thin) return h.dy == 0;
      if (narrow) return h.dx == 0;
      if (h.dy == 0) return elH >= 3 * size;
      if (h.dx == 0) return elW >= 3 * size;
      return true;
    }

    return [
      for (final h in handles)
        if (fits(h))
          Positioned(
            left: elW * (h.dx + 1) / 2,
            top: elH * (h.dy + 1) / 2,
            child: MouseRegion(
              cursor: h.cursor,
              child: Listener(
                onPointerDown: (e) {
                  if (e.buttons != 1 || _gesture != null) return;
                  _begin(_Gesture(e.pointer, e.position, el,
                      dx: h.dx, dy: h.dy));
                },
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    border: Border.all(
                        color: withAlpha(AppColors.foreground, 0.6),
                        width: 1.5 / widget.scale),
                    borderRadius: BorderRadius.circular(100),
                    boxShadow: AppColors.shadowSm,
                  ),
                ),
              ),
            ),
          ),
    ];
  }
}

CanvasElement _withPos(CanvasElement el, double x, double y) {
  if (el is TextElement) return el.copyWith(x: x, y: y);
  if (el is ShapeElement) return el.copyWith(x: x, y: y);
  if (el is ImageElement) return el.copyWith(x: x, y: y);
  if (el is QrElement) return el.copyWith(x: x, y: y);
  if (el is BarcodeElement) return el.copyWith(x: x, y: y);
  if (el is TableElement) return el.copyWith(x: x, y: y);
  if (el is ContainerElement) return el.copyWith(x: x, y: y);
  return el;
}

CanvasElement _withGeom(CanvasElement el, double x, double y, double w, double h) {
  if (el is TextElement) return el.copyWith(x: x, y: y, width: w, height: h);
  if (el is ShapeElement) return el.copyWith(x: x, y: y, width: w, height: h);
  if (el is ImageElement) return el.copyWith(x: x, y: y, width: w, height: h);
  if (el is QrElement) return el.copyWith(x: x, y: y, width: w, height: h);
  if (el is BarcodeElement) return el.copyWith(x: x, y: y, width: w, height: h);
  if (el is TableElement) return el.copyWith(x: x, y: y, width: w, height: h);
  if (el is ContainerElement) return el.copyWith(x: x, y: y, width: w, height: h);
  return el;
}
