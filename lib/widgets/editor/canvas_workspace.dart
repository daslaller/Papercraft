import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/element_model.dart';
import '../../models/template_model.dart';
import '../../state/editor_state.dart';
import '../../theme/app_colors.dart';
import 'canvas_element_widget.dart';
import 'element_renderer.dart';

class CanvasWorkspace extends StatefulWidget {
  const CanvasWorkspace({super.key});

  @override
  State<CanvasWorkspace> createState() => _CanvasWorkspaceState();
}

class _CanvasWorkspaceState extends State<CanvasWorkspace> {
  final _workspaceKey = GlobalKey();
  final _focus = FocusNode(debugLabel: 'canvas');

  /// Whether Pan was on before Space was held down; null while it is not.
  bool? _panBeforeSpace;
  bool _isPanning = false;
  Offset _panStart = Offset.zero;
  Offset _panOffsetStart = Offset.zero;

  /// Ties each section on the sheet to its name in the margin.
  final _sectionLinks = <String, LayerLink>{};

  /// Width of the margin the section names are drawn in.
  static const _sectionNameGutter = 40.0;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<EditorState>();
    final template = state.template;
    if (template == null) return const SizedBox.expand();

    final canvasW = mmToPx(template.canvasWidthMm);
    final canvasH = mmToPx(template.canvasHeightMm);
    final scale = state.zoom / 100;

    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (_, e) => _handleKey(e, state),
      onFocusChange: (focused) {
        if (!focused) _releaseSpace(state);
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewSize = Size(constraints.maxWidth, constraints.maxHeight);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final box = _workspaceKey.currentContext?.findRenderObject() as RenderBox?;
            final origin = box?.localToGlobal(Offset.zero) ?? Offset.zero;
            state.setViewportGeometry(viewSize, origin);
          });
          return Listener(
            onPointerDown: (e) => _onPointerDown(e, state),
            onPointerMove: (e) => _onPointerMove(e, state),
            onPointerUp: (e) => _onPointerUp(e, state),
            onPointerSignal: (e) => _onScroll(e, state),
            child: GestureDetector(
              onTap: () => state.deselect(),
              child: Container(
                key: _workspaceKey,
                color: AppColors.workspaceBg,
                child: CustomPaint(
                  painter: _DotGridPainter(),
                  child: Stack(children: [
                    // Canvas container — ClipRect + OverflowBox prevents layout
                    // breakage at any zoom level while still allowing pan overflow.
                    Positioned.fill(
                      child: ClipRect(
                        child: OverflowBox(
                          minWidth: 0,
                          minHeight: 0,
                          maxWidth: double.infinity,
                          maxHeight: double.infinity,
                          child: Transform.translate(
                            offset: state.panOffset,
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.all(48),
                                child: SizedBox(
                                  width: canvasW * scale,
                                  height: canvasH * scale,
                                  // The sheet is laid out at its own size and
                                  // only drawn scaled. Handed the scaled size
                                  // above, it would be scaled twice.
                                  child: OverflowBox(
                                    alignment: Alignment.topLeft,
                                    minWidth: canvasW,
                                    maxWidth: canvasW,
                                    minHeight: canvasH,
                                    maxHeight: canvasH,
                                    child: Transform.scale(
                                      scale: scale,
                                      alignment: Alignment.topLeft,
                                      child: _buildCanvas(
                                          state, template, canvasW, canvasH),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCanvas(
      EditorState state, Template template, double canvasW, double canvasH) {
    final bg = template.backgroundColor;
    Color bgColor;
    try {
      bgColor = Color(int.parse('FF${bg.replaceAll('#', '')}', radix: 16));
    } catch (_) {
      bgColor = AppColors.card;
    }

    // Sort elements by zIndex
    final absSorted = state.elements
        .where((e) => !e.isSection && e.x != null)
        .toList()
      ..sort((a, b) => a.zIndex.compareTo(b.zIndex));

    final sections =
        state.elements.where((e) => e.isSection).toList();

    _sectionLinks.removeWhere((id, _) => !sections.any((e) => e.id == id));

    final sheet = Container(
      width: canvasW,
      height: canvasH,
      decoration: BoxDecoration(
        color: bgColor,
        boxShadow: AppColors.shadowCanvas,
        borderRadius: BorderRadius.circular(2),
      ),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Grid overlay
          if (state.gridEnabled)
            Positioned.fill(
              child: CustomPaint(painter: _CanvasGridPainter(pitch: state.gridPitch)),
            ),

          // Sections at top
          if (sections.isNotEmpty)
            Positioned(
              top: 0, left: 0, right: 0,
              child: Column(
                children: sections.map((e) =>
                  _buildSectionContainer(e, state)).toList(),
              ),
            ),

          // Absolute elements
          ...absSorted.map((e) => CanvasElementWidget(
            key: ValueKey(e.id),
            el: e,
            selected: state.selectedId == e.id,
            scale: state.zoom / 100,
            snapEnabled: state.snapEnabled,
            canvasW: canvasW,
            canvasH: canvasH,
            previewRecord: state.previewMode ? state.previewRecord : null,
            previewEntityName: state.previewMode ? state.previewEntityName : null,
            onUpdate: (updated) => state.updateElement(e.id, updated),
            onCommit: (updated) => state.commitUpdate(e.id, updated),
            onSelect: () => state.select(e.id),
            onSnapGuides: (guides) => state.setSnapGuides(guides),
          )),

          // Snap guides
          ...state.snapGuides.map((g) => g.type == 'v'
              ? Positioned(
                  left: g.pos,
                  top: 0,
                  bottom: 0,
                  child: Container(
                      width: 1, color: AppColors.accent),
                )
              : Positioned(
                  top: g.pos,
                  left: 0,
                  right: 0,
                  child: Container(
                      height: 1, color: AppColors.accent),
                )),

          // Canvas size label
          Positioned(
            bottom: -28,
            left: 0,
            right: 0,
            child: Text(
              '${template.canvasSize} · ${template.canvasWidthMm.toStringAsFixed(0)}×${template.canvasHeightMm.toStringAsFixed(0)} mm',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 11,
                  color: withAlpha(AppColors.foreground, 0.35)),
            ),
          ),
        ],
      ),
    );
    // The Stack stays in Preview too: moving the sheet out of it would build
    // the sheet anew, and lose a text that is being typed on it.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        sheet,
        if (!state.previewMode) _buildSectionNames(sections, canvasW, canvasH),
      ],
    );
  }

  Widget _buildSectionContainer(CanvasElement e, EditorState state) {
    final selected = state.selectedId == e.id;
    return CompositedTransformTarget(
      // Without it, removing a section hands its link to the next one, and
      // that section's name goes missing.
      key: ValueKey('section-${e.id}'),
      link: _sectionLinks.putIfAbsent(e.id, LayerLink.new),
      child: GestureDetector(
        onTap: () => state.select(e.id),
        child: Container(
          width: double.infinity,
          constraints: BoxConstraints(
              minHeight: e is ContainerElement ? e.minHeight : 0),
          decoration: BoxDecoration(
            border: Border.all(
              color: selected
                  ? withAlpha(AppColors.foreground, 0.7)
                  : withAlpha(AppColors.foreground, 0.1),
              width: selected ? 1.5 : 1,
              style: selected ? BorderStyle.solid : BorderStyle.none,
            ),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              IgnorePointer(
                child: ElementRenderer(
                  el: e,
                  record: state.previewMode ? state.previewRecord : null,
                  entityName:
                      state.previewMode ? state.previewEntityName : null,
                  showTokenChips: !state.previewMode,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A section holding one ruled line is a few pixels tall, so its name would
  /// be written across the next section's.
  static bool _hasRoomForName(CanvasElement section) {
    if (section is! ContainerElement || section.children.length != 1) {
      return true;
    }
    final only = section.children.single;
    return only is! ShapeElement || (only.height ?? 12) >= 12;
  }

  /// The ROW / COL names, in the margin beside the sheet. They follow their
  /// sections rather than sit in them: the sheet clips what leaves it, and a
  /// name drawn on the sheet covers whatever the section prints there.
  Widget _buildSectionNames(
      List<CanvasElement> sections, double canvasW, double canvasH) {
    return Positioned(
      left: canvasW,
      top: 0,
      width: _sectionNameGutter,
      height: canvasH,
      child: IgnorePointer(
        child: ClipRect(
          child: Stack(
            children: [
              for (final e in sections.where(_hasRoomForName))
                CompositedTransformFollower(
                  key: ValueKey('section-name-${e.id}'),
                  link: _sectionLinks.putIfAbsent(e.id, LayerLink.new),
                  showWhenUnlinked: false,
                  targetAnchor: Alignment.topRight,
                  offset: const Offset(6, 0),
                  child: Text(
                    switch (e.type) {
                      'row' => 'ROW',
                      'table' => 'TABLE',
                      _ => 'COL',
                    },
                    style: TextStyle(
                      fontSize: 9,
                      color: withAlpha(AppColors.foreground, 0.45),
                      height: 1.4,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Input handling ────────────────────────────────────────────────────────────

  void _onPointerDown(PointerDownEvent e, EditorState state) {
    // A press on the canvas takes the keyboard back from a field in a side
    // panel, or Delete and Ctrl+Z would do nothing after one was used. Once
    // the press is dealt with, since it is also what makes that field let go.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted && !_focus.hasFocus) _focus.requestFocus();
      })
      ..ensureVisualUpdate();

    // Middle-click always pans. Left-click pans only when pan mode is on
    // AND no element has already claimed this pointer down event.
    // Child Listener (CanvasElementWidget) fires before parent, so
    // elementDragActive is set to true before we get here.
    final isPanGesture = e.buttons == 4 ||
        (state.panMode && !state.elementDragActive);
    if (isPanGesture) {
      _isPanning = true;
      _panStart = e.position;
      _panOffsetStart = state.panOffset;
    }
  }

  void _onPointerMove(PointerMoveEvent e, EditorState state) {
    if (_isPanning) {
      state.setPanOffset(_panOffsetStart + (e.position - _panStart));
    }
  }

  void _onPointerUp(PointerUpEvent e, EditorState state) {
    _isPanning = false;
    state.endElementDrag(); // safety reset if element drag ended without cleanup
  }

  void _onScroll(PointerSignalEvent e, EditorState state) {
    if (e is PointerScrollEvent) {
      final isCtrl = HardwareKeyboard.instance.isControlPressed ||
          HardwareKeyboard.instance.isMetaPressed;
      if (isCtrl) {
        if (e.scrollDelta.dy < 0) {
          state.zoomIn();
        } else {
          state.zoomOut();
        }
      }
    }
  }

  // ignore unused: PointerScrollEvent is from gestures package

  void _releaseSpace(EditorState state) {
    final before = _panBeforeSpace;
    if (before == null) return;
    _panBeforeSpace = null;
    state.setPanMode(before);
  }

  KeyEventResult _handleKey(KeyEvent e, EditorState state) {
    if (e is KeyUpEvent && e.logicalKey == LogicalKeyboardKey.space) {
      _releaseSpace(state);
      return KeyEventResult.ignored;
    }
    if (e is! KeyDownEvent) return KeyEventResult.ignored;

    final isCtrl = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final isShift = HardwareKeyboard.instance.isShiftPressed;

    // The keys belong to the text being written on the sheet, whose field is
    // inside this one. Backspace there would take the whole element away.
    if (!_focus.hasPrimaryFocus) {
      if (isCtrl && e.logicalKey == LogicalKeyboardKey.keyS) {
        _focus.requestFocus(); // ends the writing, which keeps the text
        scheduleMicrotask(state.save);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (e.logicalKey == LogicalKeyboardKey.space) {
      _panBeforeSpace ??= state.panMode;
      state.setPanMode(true);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.delete ||
        e.logicalKey == LogicalKeyboardKey.backspace) {
      state.deleteSelected();
      return KeyEventResult.handled;
    }
    if (isCtrl && !isShift && e.logicalKey == LogicalKeyboardKey.keyZ) {
      state.undo();
      return KeyEventResult.handled;
    }
    if ((isCtrl && isShift && e.logicalKey == LogicalKeyboardKey.keyZ) ||
        (isCtrl && e.logicalKey == LogicalKeyboardKey.keyY)) {
      state.redo();
      return KeyEventResult.handled;
    }
    if (isCtrl && e.logicalKey == LogicalKeyboardKey.keyS) {
      state.save();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.keyG) {
      state.toggleGrid();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.keyS) {
      state.toggleSnap();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.equal ||
        e.logicalKey == LogicalKeyboardKey.add) {
      state.zoomIn();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.minus) {
      state.zoomOut();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }
}

class _DotGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x24000000);
    const spacing = 24.0;
    for (double x = 0; x < size.width; x += spacing) {
      for (double y = 0; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

class _CanvasGridPainter extends CustomPainter {
  final double pitch;
  const _CanvasGridPainter({this.pitch = 10});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x1F000000);
    for (double x = 0; x < size.width; x += pitch) {
      for (double y = 0; y < size.height; y += pitch) {
        canvas.drawCircle(Offset(x, y), 1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_CanvasGridPainter old) => old.pitch != pitch;
}
