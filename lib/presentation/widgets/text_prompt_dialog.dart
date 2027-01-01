import 'package:flutter/material.dart';

/// Shows a single-field text prompt dialog whose [TextEditingController] is
/// owned and disposed safely inside a [StatefulWidget] (avoiding the Flutter
/// "TextEditingController was used after being disposed" crash during dialog
/// exit animations).
Future<String?> showTextPromptDialog(
  BuildContext context, {
  required String title,
  required String labelText,
  required String confirmLabel,
  required String cancelLabel,
  String initialValue = '',
  String? hintText,
  IconData? prefixIcon,
  TextInputType? keyboardType,
  TextDirection? textDirection,
  double maxWidth = 400,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _TextPromptDialog(
      title: title,
      labelText: labelText,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      initialValue: initialValue,
      hintText: hintText,
      prefixIcon: prefixIcon,
      keyboardType: keyboardType,
      textDirection: textDirection,
      maxWidth: maxWidth,
    ),
  );
}

class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    required this.labelText,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.initialValue,
    this.hintText,
    this.prefixIcon,
    this.keyboardType,
    this.textDirection,
    required this.maxWidth,
  });

  final String title;
  final String labelText;
  final String confirmLabel;
  final String cancelLabel;
  final String initialValue;
  final String? hintText;
  final IconData? prefixIcon;
  final TextInputType? keyboardType;
  final TextDirection? textDirection;
  final double maxWidth;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      title: Text(widget.title),
      content: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.maxWidth),
        child: TextField(
          controller: _controller,
          autofocus: true,
          scrollPadding: const EdgeInsets.only(bottom: 100),
          keyboardType: widget.keyboardType,
          textDirection: widget.textDirection,
          decoration: InputDecoration(
            labelText: widget.labelText,
            hintText: widget.hintText,
            prefixIcon: widget.prefixIcon != null
                ? Icon(widget.prefixIcon, size: 19)
                : null,
          ),
          onSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
