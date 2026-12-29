import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/element_model.dart';
import '../../state/editor_state.dart';
import '../../theme/app_colors.dart';
import '../common/color_input.dart';
import '../common/commit_fields.dart';
import '../common/gradient_editor.dart';
import '../common/paper_chrome.dart';
import 'properties/table_properties.dart';

// ── Common small widgets ─────────────────────────────────────────────────────

class _SectionHeader extends StatefulWidget {
  final String title;
  final bool defaultOpen;
  final Widget child;

  const _SectionHeader({
    required this.title,
    this.defaultOpen = true,
    required this.child,
  });

  @override
  State<_SectionHeader> createState() => _SectionHeaderState();
}

class _SectionHeaderState extends State<_SectionHeader> {
  late bool _open;

  @override
  void initState() {
    super.initState();
    _open = widget.defaultOpen;
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      GestureDetector(
        onTap: () => setState(() => _open = !_open),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: Colors.transparent,
          child: Row(children: [
            Expanded(child: PaperFieldLabel(widget.title)),
            RotatedBox(
              quarterTurns: _open ? 1 : 0,
              child: const Text('›',
                  style: TextStyle(
                      fontSize: 12,
                      color: AppColors.mutedForeground,
                      fontWeight: FontWeight.w300,
                      height: 1)),
            ),
          ]),
        ),
      ),
      if (_open)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: widget.child,
        ),
      const Divider(height: 1, color: AppColors.border),
    ]);
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Text(text,
      style: const TextStyle(
          fontSize: 10, color: AppColors.mutedForeground, height: 1.6));
}

// ── Main Properties Panel ─────────────────────────────────────────────────────

class PropertiesPanel extends StatelessWidget {
  const PropertiesPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<EditorState>();
    final el = state.selectedElement;

    if (el == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.secondary,
                borderRadius: BorderRadius.circular(100),
              ),
              child: const Center(
                  child: Text('↖',
                      style: TextStyle(color: AppColors.mutedForeground))),
            ),
            const SizedBox(height: 12),
            const Text('Select an element\nto inspect',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 12,
                    color: AppColors.mutedForeground,
                    height: 1.5)),
          ]),
        ),
      );
    }

    void update(CanvasElement updated) {
      state.commitUpdate(el.id, updated);
    }

    // Its own fields for every element, so what is being written when another
    // one is chosen stays with the element it was written for.
    return ListView(key: ValueKey(el.id), children: [
      // Position & Size (for absolute elements)
      if (el.x != null) _buildPositionSection(el, update),

      // Flex child controls (when inside a row/col)
      if (el.x == null) _buildFlexChildSection(el, update),

      // Type-specific sections
      if (el is TextElement) _buildTextSection(el, update),
      if (el is ShapeElement) _buildShapeSection(el, update),
      if (el is ImageElement) _buildImageSection(el, update),
      if (el is QrElement) _buildQrSection(el, update),
      if (el is BarcodeElement) _buildBarcodeSection(el, update),
      if (el is TableElement)
        _SectionHeader(
          title: 'Table',
          child: TableProperties(el: el, update: update),
        ),
      if (el is ContainerElement) _buildLayoutSection(el, update),

      // Elevation (absolute only, and only what is drawn with a shadow)
      if (el.x != null && (el is ShapeElement || el is ContainerElement))
        _buildElevationSection(el, update),

      // Layer (absolute only)
      if (el.x != null) _buildLayerSection(el, state),

      const SizedBox(height: 20),
    ]);
  }

  Widget _buildPositionSection(
      CanvasElement el, void Function(CanvasElement) update) {
    return _SectionHeader(
      title: 'Position & Size',
      child: Column(children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('X'),
            NumberField(
              value: el.x ?? 0,
              onChanged: (v) => update(_withX(el, v)),
            ),
          ])),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('Y'),
            NumberField(
              value: el.y ?? 0,
              onChanged: (v) => update(_withY(el, v)),
            ),
          ])),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('W'),
            NumberField(
              value: el.width ?? 100,
              min: 1,
              onChanged: (v) => update(_withW(el, v)),
            ),
          ])),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('H'),
            NumberField(
              value: el.height ?? 100,
              min: 1,
              onChanged: (v) => update(_withH(el, v)),
            ),
          ])),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('Rotation'),
            NumberField(
              value: el.rotation,
              min: -180,
              max: 180,
              onChanged: (v) => update(_withRot(el, v)),
            ),
          ])),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('Opacity %'),
            NumberField(
              value: el.opacity * 100,
              min: 0,
              max: 100,
              onChanged: (v) => update(_withOp(el, v / 100)),
            ),
          ])),
        ]),
      ]),
    );
  }

  Widget _buildTextSection(
      TextElement el, void Function(CanvasElement) update) {
    return _SectionHeader(
      title: 'Text',
      child: Column(children: [
        // Font family
        const _Label('Font'),
        const SizedBox(height: 4),
        _Dropdown(
          value: el.fontFamily,
          items: {
            for (final f in const [
              'Inter', 'Playfair Display', 'Lora', 'DM Mono',
              'Georgia', 'Arial', 'Helvetica', 'Times New Roman', 'Courier New'
            ])
              f: f,
          },
          inOwnFont: true,
          onChanged: (v) => update(el.copyWith(fontFamily: v)),
        ),
        const SizedBox(height: 8),
        // Size + Leading
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('Size'),
            NumberField(value: el.fontSize, min: 6, max: 200,
                onChanged: (v) => update(el.copyWith(fontSize: v))),
          ])),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('Leading'),
            NumberField(value: el.lineHeight, min: 0.8, max: 4,
                onChanged: (v) => update(el.copyWith(lineHeight: v))),
          ])),
        ]),
        const SizedBox(height: 8),
        // Tracking (letter-spacing)
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('Tracking'),
            NumberField(
              value: el.letterSpacing ?? 0,
              min: -10,
              max: 50,
              onChanged: (v) => update(v == 0
                  ? el.copyWith(clearLetterSpacing: true)
                  : el.copyWith(letterSpacing: v)),
            ),
          ])),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('Underline'),
            const SizedBox(height: 4),
            _ToggleButton(
              on: el.textDecoration == 'underline',
              onTap: () => update(el.textDecoration == 'underline'
                  ? el.copyWith(clearDecoration: true)
                  : el.copyWith(textDecoration: 'underline')),
            ),
          ])),
        ]),
        const SizedBox(height: 8),
        // Weight + Style
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('Weight'),
            _Dropdown(
              // Two ways to say the same: a template may say either.
              value: switch (el.fontWeight) {
                '400' => 'normal',
                '700' => 'bold',
                final w => w,
              },
              items: const {
                '300': 'Light',
                'normal': 'Regular',
                '500': 'Medium',
                '600': 'Semibold',
                'bold': 'Bold',
                '800': 'ExtraBold',
              },
              onChanged: (v) => update(el.copyWith(fontWeight: v)),
            ),
          ])),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('Style'),
            _Dropdown(
              value: el.fontStyle,
              items: const {'normal': 'Normal', 'italic': 'Italic'},
              onChanged: (v) => update(el.copyWith(fontStyle: v)),
            ),
          ])),
        ]),
        const SizedBox(height: 8),
        // Text align
        const _Label('Align'),
        const SizedBox(height: 4),
        Row(children: [
          for (final align in ['left', 'center', 'right', 'justify']) ...[
            Expanded(child: _AlignButton(
              icon: switch (align) {
                'center' => Icons.format_align_center,
                'right' => Icons.format_align_right,
                'justify' => Icons.format_align_justify,
                _ => Icons.format_align_left,
              },
              active: el.textAlign == align,
              onTap: () => update(el.copyWith(textAlign: align)),
            )),
            if (align != 'justify') const SizedBox(width: 4),
          ],
        ]),
        const SizedBox(height: 8),
        // Color
        const _Label('Color'),
        const SizedBox(height: 4),
        ColorInput(
          value: el.color,
          onChanged: (v) => update(el.copyWith(color: v)),
        ),
        const SizedBox(height: 12),
        // Gradient
        GradientEditor(
          gradient: el.textGradient,
          onChanged: (g) => update(el.copyWith(textGradient: g, clearGradient: g == null)),
        ),
        // AlignSelf (shown for flex children)
        if (el.x == null && el.y == null) ...[
          const SizedBox(height: 12),
          const _Label('Align self'),
          const SizedBox(height: 4),
          _AlignSelfDropdown(
            value: el.alignSelf ?? 'auto',
            onChanged: (v) => update(el.copyWith(alignSelf: v)),
          ),
        ],
      ]),
    );
  }

  Widget _buildShapeSection(
      ShapeElement el, void Function(CanvasElement) update) {
    return _SectionHeader(
      title: 'Shape',
      child: Column(children: [
        const _Label('Fill'),
        const SizedBox(height: 4),
        ColorInput(value: el.fill, onChanged: (v) => update(el.copyWith(fill: v))),
        const SizedBox(height: 8),
        const _Label('Stroke'),
        const SizedBox(height: 4),
        ColorInput(value: el.stroke, onChanged: (v) => update(el.copyWith(stroke: v))),
        const SizedBox(height: 8),
        const _Label('Stroke W'),
        const SizedBox(height: 4),
        NumberField(value: el.strokeWidth, min: 0, max: 20,
            onChanged: (v) => update(el.copyWith(strokeWidth: v))),
        const SizedBox(height: 12),
        _CornerRadiusEditor(
          corners: el.corners,
          onUniform: (v) => update(el.copyWith(
            borderRadius: v,
            clearCornerRadii: true,
          )),
          onUnlink: () {
            final u = el.corners.asUnlinked();
            update(el.copyWith(
              borderRadius: u.borderRadius,
              borderRadiusTL: u.borderRadiusTL,
              borderRadiusTR: u.borderRadiusTR,
              borderRadiusBR: u.borderRadiusBR,
              borderRadiusBL: u.borderRadiusBL,
            ));
          },
          onCorner: (tl, tr, br, bl) => update(el.copyWith(
            borderRadiusTL: tl,
            borderRadiusTR: tr,
            borderRadiusBR: br,
            borderRadiusBL: bl,
          )),
        ),
        const SizedBox(height: 12),
        GradientEditor(
          gradient: el.gradient,
          onChanged: (g) => update(el.copyWith(gradient: g, clearGradient: g == null)),
        ),
        if (el.x == null && el.y == null) ...[
          const SizedBox(height: 12),
          const _Label('Align self'),
          const SizedBox(height: 4),
          _AlignSelfDropdown(
            value: el.alignSelf ?? 'auto',
            onChanged: (v) => update(el.copyWith(alignSelf: v)),
          ),
        ],
      ]),
    );
  }

  Widget _buildImageSection(
      ImageElement el, void Function(CanvasElement) update) {
    return _SectionHeader(
      title: 'Image',
      child: Column(children: [
        const _Label('URL'),
        const SizedBox(height: 4),
        CommitTextField(
          value: el.src,
          hint: 'https://…',
          onChanged: (v) => update(el.copyWith(src: v)),
        ),
        const SizedBox(height: 8),
        const _Label('Fit'),
        const SizedBox(height: 4),
        _Dropdown(
          value: el.objectFit,
          items: {
            for (final f in const ['cover', 'contain', 'fill', 'none']) f: f,
          },
          onChanged: (v) => update(el.copyWith(objectFit: v)),
        ),
        const SizedBox(height: 8),
        _CornerRadiusEditor(
          corners: el.corners,
          onUniform: (v) => update(el.copyWith(
            borderRadius: v,
            clearCornerRadii: true,
          )),
          onUnlink: () {
            final u = el.corners.asUnlinked();
            update(el.copyWith(
              borderRadius: u.borderRadius,
              borderRadiusTL: u.borderRadiusTL,
              borderRadiusTR: u.borderRadiusTR,
              borderRadiusBR: u.borderRadiusBR,
              borderRadiusBL: u.borderRadiusBL,
            ));
          },
          onCorner: (tl, tr, br, bl) => update(el.copyWith(
            borderRadiusTL: tl,
            borderRadiusTR: tr,
            borderRadiusBR: br,
            borderRadiusBL: bl,
          )),
        ),
      ]),
    );
  }

  Widget _buildQrSection(QrElement el, void Function(CanvasElement) update) {
    return _SectionHeader(
      title: 'QR Code',
      child: Column(children: [
        const _Label('Content / URL'),
        const SizedBox(height: 4),
        CommitTextField(
          value: el.content,
          hint: 'https://…',
          onChanged: (v) => update(el.copyWith(content: v)),
        ),
      ]),
    );
  }

  Widget _buildBarcodeSection(
      BarcodeElement el, void Function(CanvasElement) update) {
    return _SectionHeader(
      title: 'Barcode',
      child: Column(children: [
        const _Label('Value / Field'),
        const SizedBox(height: 4),
        CommitTextField(
          value: el.content,
          hint: '1234567890 or {{field}}',
          onChanged: (v) => update(el.copyWith(content: v)),
        ),
        const SizedBox(height: 8),
        const _Label('Format'),
        const SizedBox(height: 4),
        _Dropdown(
          value: el.format,
          items: {
            for (final f in const [
              'CODE128', 'CODE39', 'EAN13', 'EAN8',
              'UPC', 'ITF14', 'MSI', 'pharmacode'
            ])
              f: f,
          },
          onChanged: (v) => update(el.copyWith(format: v)),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('Color'),
            ColorInput(value: el.color, onChanged: (v) => update(el.copyWith(color: v))),
          ])),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('BG'),
            ColorInput(value: el.background, onChanged: (v) => update(el.copyWith(background: v))),
          ])),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          const Text('Show text', style: TextStyle(fontSize: 11, color: AppColors.mutedForeground)),
          const Spacer(),
          _ToggleButton(
            on: el.displayValue,
            onTap: () => update(el.copyWith(displayValue: !el.displayValue)),
          ),
        ]),
      ]),
    );
  }

  Widget _buildFlexChildSection(
      CanvasElement el, void Function(CanvasElement) update) {
    final flex = switch (el) {
      TextElement e => e.flex ?? 1,
      ShapeElement e => e.flex ?? 1,
      ImageElement e => e.flex ?? 1,
      QrElement e => e.flex ?? 1,
      BarcodeElement e => e.flex ?? 1,
      ContainerElement e => e.flex ?? 1,
      _ => 1,
    };

    void setFlex(int v) {
      final clamped = v.clamp(1, 12);
      update(switch (el) {
        TextElement e => e.copyWith(flex: clamped),
        ShapeElement e => e.copyWith(flex: clamped),
        ImageElement e => e.copyWith(flex: clamped),
        QrElement e => e.copyWith(flex: clamped),
        BarcodeElement e => e.copyWith(flex: clamped),
        ContainerElement e => e.copyWith(flex: clamped),
        _ => el,
      });
    }

    void setHeight(double? v) {
      update(switch (el) {
        TextElement e => e.copyWith(height: v, clearHeight: v == null),
        ShapeElement e => e.copyWith(height: v, clearHeight: v == null),
        ImageElement e => e.copyWith(height: v, clearHeight: v == null),
        QrElement e => e.copyWith(height: v, clearHeight: v == null),
        BarcodeElement e => e.copyWith(height: v, clearHeight: v == null),
        ContainerElement e => e.copyWith(height: v, clearHeight: v == null),
        TableElement e => e.copyWith(height: v, clearHeight: v == null),
        _ => el,
      });
    }

    return _SectionHeader(
      title: 'Flex child',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const _Label('Flex weight  (higher = wider share in Row)'),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(
            child: SliderTheme(
              data: const SliderThemeData(trackHeight: 2),
              child: Slider(
                value: flex.toDouble().clamp(1, 12),
                min: 1,
                max: 12,
                divisions: 11,
                label: '$flex',
                onChanged: (v) => setFlex(v.round()),
              ),
            ),
          ),
          SizedBox(
            width: 32,
            child: Text('$flex',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
          ),
        ]),
        const SizedBox(height: 8),
        const _Label('Height (leave blank = auto)'),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(
            child: NumberField(
              value: el.height ?? 0,
              min: 0,
              max: 2000,
              onChanged: (v) => setHeight(v <= 0 ? null : v),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 32),
            ),
            onPressed: () => setHeight(null),
            child: const Text('Auto', style: TextStyle(fontSize: 11)),
          ),
        ]),
      ]),
    );
  }

  Widget _buildLayoutSection(
      ContainerElement el, void Function(CanvasElement) update) {
    return _SectionHeader(
      title: 'Layout',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Axis selector: Row | Column
        const _Label('Axis'),
        const SizedBox(height: 4),
        Container(
          decoration: BoxDecoration(
            color: AppColors.secondary,
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.all(2),
          child: Row(children: [
            _ModeBtn(label: '↔ Row',    value: 'row', current: el.type, onTap: (m) => update(el.copyWith(type: m))),
            _ModeBtn(label: '↕ Column', value: 'col', current: el.type, onTap: (m) => update(el.copyWith(type: m))),
          ]),
        ),
        const SizedBox(height: 12),
        // Section toggle — individual override; global setting is the new-element default
        Row(children: [
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Label('Section layout'),
            Text(
              'Flows with document instead of free position',
              style: TextStyle(fontSize: 9, color: AppColors.mutedForeground, height: 1.4),
            ),
          ])),
          const SizedBox(width: 8),
          _ToggleButton(
            on: el.isSection,
            onTap: () {
              if (el.isSection) {
                // Switching to absolute: give it a position if it doesn't have one
                update(el.copyWith(
                  isSection: false,
                  x: el.x ?? 20,
                  y: el.y ?? 20,
                  width: el.width ?? 200,
                  height: el.height ?? 80,
                ));
              } else {
                update(el.copyWith(isSection: true));
              }
            },
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('Gap'),
            NumberField(value: el.gap, min: 0, max: 100,
                onChanged: (v) => update(el.copyWith(gap: v))),
          ])),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('Padding'),
            NumberField(value: el.padding, min: 0, max: 80,
                onChanged: (v) => update(el.copyWith(padding: v))),
          ])),
        ]),
        const SizedBox(height: 12),
        const _Label('Background'),
        const SizedBox(height: 4),
        ColorInput(
          value: el.background,
          onChanged: (v) => update(el.copyWith(background: v)),
        ),
        const SizedBox(height: 8),
        _CornerRadiusEditor(
          corners: el.corners,
          onUniform: (v) => update(el.copyWith(
            borderRadius: v,
            clearCornerRadii: true,
          )),
          onUnlink: () {
            final u = el.corners.asUnlinked();
            update(el.copyWith(
              borderRadius: u.borderRadius,
              borderRadiusTL: u.borderRadiusTL,
              borderRadiusTR: u.borderRadiusTR,
              borderRadiusBR: u.borderRadiusBR,
              borderRadiusBL: u.borderRadiusBL,
            ));
          },
          onCorner: (tl, tr, br, bl) => update(el.copyWith(
            borderRadiusTL: tl,
            borderRadiusTR: tr,
            borderRadiusBR: br,
            borderRadiusBL: bl,
          )),
        ),
      ]),
    );
  }

  // ── Elevation ────────────────────────────────────────────────────────────────

  Widget _buildElevationSection(
      CanvasElement el, void Function(CanvasElement) update) {
    final shadows = ['None', 'Sm', 'Md', 'Lg', 'XL'];
    final shadowVals = {
      'None': null,
      'Sm': '0 1px 3px rgba(0,0,0,0.12), 0 1px 2px rgba(0,0,0,0.08)',
      'Md': '0 4px 12px rgba(0,0,0,0.12), 0 2px 4px rgba(0,0,0,0.08)',
      'Lg': '0 8px 24px rgba(0,0,0,0.14), 0 4px 8px rgba(0,0,0,0.08)',
      'XL': '0 16px 48px rgba(0,0,0,0.18), 0 6px 12px rgba(0,0,0,0.10)',
    };

    final current = el is ShapeElement ? el.boxShadow :
                    el is ContainerElement ? el.boxShadow : null;

    return _SectionHeader(
      title: 'Elevation',
      defaultOpen: false,
      child: Wrap(spacing: 4, runSpacing: 4, children: shadows.map((s) {
        final active = current == shadowVals[s];
        return GestureDetector(
          onTap: () {
            final val = shadowVals[s];
            if (el is ShapeElement) update(el.copyWith(boxShadow: val, clearShadow: val == null));
            if (el is ContainerElement) update(el.copyWith(boxShadow: val, clearShadow: val == null));
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: active ? AppColors.accent : Colors.transparent,
              border: Border.all(
                color: active ? AppColors.accent : AppColors.border),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(s, style: TextStyle(
                fontSize: 10,
                color: active ? AppColors.accentForeground : AppColors.mutedForeground)),
          ),
        );
      }).toList()),
    );
  }

  Widget _buildLayerSection(CanvasElement el, EditorState state) {
    return _SectionHeader(
      title: 'Layer',
      defaultOpen: false,
      child: Column(children: [
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: () => state.bringForward(el.id),
            icon: const Icon(Icons.keyboard_arrow_up, size: 11),
            label: const Text('Forward', style: TextStyle(fontSize: 11)),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 6),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
          )),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(
            onPressed: () => state.sendBack(el.id),
            icon: const Icon(Icons.keyboard_arrow_down, size: 11),
            label: const Text('Back', style: TextStyle(fontSize: 11)),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 6),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
          )),
        ]),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => state.deleteElement(el.id),
            icon: const Icon(Icons.delete_outline, size: 11, color: AppColors.destructive),
            label: const Text('Delete element',
                style: TextStyle(fontSize: 11, color: AppColors.destructive)),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AppColors.destructive, width: 0.5),
              padding: const EdgeInsets.symmetric(vertical: 6),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
          ),
        ),
      ]),
    );
  }
}

/// A list to choose from. A value that is not in it, from an older template or
/// one made in code, is shown as an item of its own.
class _Dropdown extends StatelessWidget {
  final String value;
  final Map<String, String> items;
  final bool inOwnFont;
  final void Function(String) onChanged;

  const _Dropdown({
    required this.value,
    required this.items,
    this.inOwnFont = false,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
        value: value,
        isDense: true,
        isExpanded: true,
        decoration: InputDecoration(
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: AppColors.border)),
        ),
        items: [
          for (final MapEntry(:key, value: label) in {
            if (!items.containsKey(value)) value: value,
            ...items,
          }.entries)
            DropdownMenuItem(
              value: key,
              child: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: inOwnFont ? 12 : 11,
                      fontFamily: inOwnFont ? key : null)),
            ),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      );
}

class _AlignButton extends StatelessWidget {
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const _AlignButton({required this.icon, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: active ? AppColors.foreground : Colors.transparent,
        border: Border.all(
            color: active ? AppColors.foreground : AppColors.border),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Icon(icon,
          size: 12,
          color: active ? AppColors.background : AppColors.mutedForeground),
    ),
  );
}

class _AlignSelfDropdown extends StatelessWidget {
  final String value;
  final void Function(String) onChanged;
  const _AlignSelfDropdown({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => _Dropdown(
        value: value,
        items: const {
          'auto': 'Auto (default)',
          'flex-start': 'Start',
          'center': 'Center',
          'flex-end': 'End',
          'stretch': 'Stretch',
        },
        onChanged: onChanged,
      );
}

class _ToggleButton extends StatelessWidget {
  final bool on;
  final VoidCallback onTap;

  const _ToggleButton({required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: on ? AppColors.foreground : Colors.transparent,
        border: Border.all(color: on ? AppColors.foreground : AppColors.border),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(on ? 'On' : 'Off',
          style: TextStyle(
              fontSize: 11,
              color: on ? AppColors.background : AppColors.mutedForeground)),
    ),
  );
}

// ── Element update helpers ────────────────────────────────────────────────────

CanvasElement _withX(CanvasElement el, double v) {
  if (el is TextElement) return el.copyWith(x: v);
  if (el is ShapeElement) return el.copyWith(x: v);
  if (el is ImageElement) return el.copyWith(x: v);
  if (el is QrElement) return el.copyWith(x: v);
  if (el is BarcodeElement) return el.copyWith(x: v);
  if (el is TableElement) return el.copyWith(x: v);
  if (el is ContainerElement) return el.copyWith(x: v);
  return el;
}

CanvasElement _withY(CanvasElement el, double v) {
  if (el is TextElement) return el.copyWith(y: v);
  if (el is ShapeElement) return el.copyWith(y: v);
  if (el is ImageElement) return el.copyWith(y: v);
  if (el is QrElement) return el.copyWith(y: v);
  if (el is BarcodeElement) return el.copyWith(y: v);
  if (el is TableElement) return el.copyWith(y: v);
  if (el is ContainerElement) return el.copyWith(y: v);
  return el;
}

CanvasElement _withW(CanvasElement el, double v) {
  if (el is TextElement) return el.copyWith(width: v);
  if (el is ShapeElement) return el.copyWith(width: v);
  if (el is ImageElement) return el.copyWith(width: v);
  if (el is QrElement) return el.copyWith(width: v);
  if (el is BarcodeElement) return el.copyWith(width: v);
  if (el is TableElement) return el.copyWith(width: v);
  if (el is ContainerElement) return el.copyWith(width: v);
  return el;
}

CanvasElement _withH(CanvasElement el, double v) {
  if (el is TextElement) return el.copyWith(height: v);
  if (el is ShapeElement) return el.copyWith(height: v);
  if (el is ImageElement) return el.copyWith(height: v);
  if (el is QrElement) return el.copyWith(height: v);
  if (el is BarcodeElement) return el.copyWith(height: v);
  if (el is TableElement) return el.copyWith(height: v);
  if (el is ContainerElement) return el.copyWith(height: v);
  return el;
}

CanvasElement _withRot(CanvasElement el, double v) {
  if (el is TextElement) return el.copyWith(rotation: v);
  if (el is ShapeElement) return el.copyWith(rotation: v);
  if (el is ImageElement) return el.copyWith(rotation: v);
  if (el is QrElement) return el.copyWith(rotation: v);
  if (el is BarcodeElement) return el.copyWith(rotation: v);
  if (el is TableElement) return el.copyWith(rotation: v);
  if (el is ContainerElement) return el.copyWith(rotation: v);
  return el;
}

CanvasElement _withOp(CanvasElement el, double v) {
  if (el is TextElement) return el.copyWith(opacity: v);
  if (el is ShapeElement) return el.copyWith(opacity: v);
  if (el is ImageElement) return el.copyWith(opacity: v);
  if (el is QrElement) return el.copyWith(opacity: v);
  if (el is BarcodeElement) return el.copyWith(opacity: v);
  if (el is TableElement) return el.copyWith(opacity: v);
  if (el is ContainerElement) return el.copyWith(opacity: v);
  return el;
}

// ── Axis mode button ─────────────────────────────────────────────────────────

class _ModeBtn extends StatelessWidget {
  final String label;
  final String value;
  final String current;
  final void Function(String) onTap;

  const _ModeBtn({
    required this.label,
    required this.value,
    required this.current,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final active = value == current;
    return Expanded(
      child: GestureDetector(
        onTap: () => onTap(value),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: active ? AppColors.card : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            boxShadow: active ? AppColors.shadowSm : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              fontWeight: active ? FontWeight.w600 : FontWeight.normal,
              color: active ? AppColors.foreground : AppColors.mutedForeground,
            ),
          ),
        ),
      ),
    );
  }
}

/// Uniform or per-corner border radius editor for shape / image / row / col.
class _CornerRadiusEditor extends StatelessWidget {
  final CornerRadii corners;
  final void Function(double uniform) onUniform;
  final VoidCallback onUnlink;
  final void Function(double tl, double tr, double br, double bl) onCorner;

  const _CornerRadiusEditor({
    required this.corners,
    required this.onUniform,
    required this.onUnlink,
    required this.onCorner,
  });

  @override
  Widget build(BuildContext context) {
    final uniform = corners.isUniform;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Expanded(child: _Label('Corner radius')),
          GestureDetector(
            onTap: () {
              if (uniform) {
                onUnlink();
              } else {
                onUniform(corners.borderRadius);
              }
            },
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(
                uniform ? Icons.link : Icons.link_off,
                size: 14,
                color: uniform ? AppColors.accent : AppColors.mutedForeground,
              ),
              const SizedBox(width: 4),
              Text(
                uniform ? 'Uniform' : 'Per corner',
                style: TextStyle(
                  fontSize: 10,
                  color: uniform ? AppColors.accent : AppColors.mutedForeground,
                ),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 4),
        if (uniform)
          NumberField(
            value: corners.borderRadius,
            min: 0,
            max: 200,
            onChanged: onUniform,
          )
        else ...[
          Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Label('TL'),
                  NumberField(
                    value: corners.topLeft,
                    min: 0,
                    max: 200,
                    onChanged: (v) => onCorner(
                      v, corners.topRight, corners.bottomRight, corners.bottomLeft),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Label('TR'),
                  NumberField(
                    value: corners.topRight,
                    min: 0,
                    max: 200,
                    onChanged: (v) => onCorner(
                      corners.topLeft, v, corners.bottomRight, corners.bottomLeft),
                  ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Label('BL'),
                  NumberField(
                    value: corners.bottomLeft,
                    min: 0,
                    max: 200,
                    onChanged: (v) => onCorner(
                      corners.topLeft, corners.topRight, corners.bottomRight, v),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Label('BR'),
                  NumberField(
                    value: corners.bottomRight,
                    min: 0,
                    max: 200,
                    onChanged: (v) => onCorner(
                      corners.topLeft, corners.topRight, v, corners.bottomLeft),
                  ),
                ],
              ),
            ),
          ]),
        ],
      ],
    );
  }
}
