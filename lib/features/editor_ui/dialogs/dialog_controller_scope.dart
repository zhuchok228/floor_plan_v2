import 'package:flutter/material.dart';

class DialogControllerScope extends StatefulWidget {
  final List<TextEditingController> Function() createControllers;
  final Widget Function(
    BuildContext context,
    List<TextEditingController> controllers,
  ) builder;

  const DialogControllerScope({
    super.key,
    required this.createControllers,
    required this.builder,
  });

  @override
  State<DialogControllerScope> createState() => _DialogControllerScopeState();
}

class _DialogControllerScopeState extends State<DialogControllerScope> {
  late final List<TextEditingController> _controllers =
      widget.createControllers();

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controllers);
}
