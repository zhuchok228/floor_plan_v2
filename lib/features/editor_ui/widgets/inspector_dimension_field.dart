import 'package:flutter/material.dart';

class InspectorDimensionField extends StatefulWidget {
  final String label;
  final String value;
  final bool isDarkTheme;
  final ValueChanged<String> onCommit;
  final TextInputType keyboardType;

  const InspectorDimensionField({
    super.key,
    required this.label,
    required this.value,
    required this.isDarkTheme,
    required this.onCommit,
    this.keyboardType = const TextInputType.numberWithOptions(decimal: true),
  });

  @override
  State<InspectorDimensionField> createState() =>
      _InspectorDimensionFieldState();
}

class _InspectorDimensionFieldState extends State<InspectorDimensionField> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.value);
  late final FocusNode _focusNode = FocusNode()
    ..addListener(_handleFocusChange);

  void _handleFocusChange() {
    if (!_focusNode.hasFocus) {
      widget.onCommit(_ctrl.text);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_focusNode.hasFocus && _ctrl.text != widget.value) {
          _ctrl.text = widget.value;
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant InspectorDimensionField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_focusNode.hasFocus) {
      _ctrl.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textColor =
        widget.isDarkTheme ? Colors.white : const Color(0xFF0F172A);
    final labelColor =
        widget.isDarkTheme ? Colors.white54 : const Color(0xFF475569);
    final borderColor =
        widget.isDarkTheme ? Colors.white24 : const Color(0xFFCBD5E1);
    return TextField(
      controller: _ctrl,
      focusNode: _focusNode,
      keyboardType: widget.keyboardType,
      style: TextStyle(color: textColor, fontSize: 12),
      decoration: InputDecoration(
        labelText: widget.label,
        labelStyle: TextStyle(color: labelColor, fontSize: 11),
        isDense: true,
        filled: true,
        fillColor: widget.isDarkTheme
            ? const Color(0xFF1E293B)
            : const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: borderColor),
          borderRadius: BorderRadius.circular(6),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: Color(0xFF38BDF8)),
          borderRadius: BorderRadius.circular(6),
        ),
      ),
      onSubmitted: widget.onCommit,
    );
  }
}
