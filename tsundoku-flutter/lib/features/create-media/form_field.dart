///
/// Shared label and control layout for create and edit forms.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';

class TsundokuFormField extends StatelessWidget {
  final String label;
  final Widget child;

  const TsundokuFormField({
    super.key,
    required this.label,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: Workspace.tight,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        child,
      ],
    );
  }
}

/// Keep each field mounted when the pair reflows, preserving focus and IME state.
class MediaFieldPair extends StatelessWidget {
  final Widget first;
  final Widget? second;
  const MediaFieldPair(this.first, this.second, {super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final wide =
          bounds.maxWidth >= 24 * MediaQuery.textScalerOf(context).scale(14);
      final width = wide
          ? (bounds.maxWidth - Workspace.field) / 2
          : bounds.maxWidth;
      return Wrap(
        spacing: Workspace.field,
        runSpacing: Workspace.field,
        children: [
          SizedBox(width: width, child: first),
          if (second != null) SizedBox(width: width, child: second),
        ],
      );
    },
  );
}

/// Limit numeric inputs to nonnegative integers.
TextInputFormatter createNumberFormatter() =>
    FilteringTextInputFormatter.allow(RegExp(r'^\d{0,9}$'));

/// Text input synchronized with a caller-provided value.
class CreateTextField extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChange;
  final String? hint;
  final bool number;
  final TextInputType? keyboardType;
  final FocusNode? focusNode;
  final List<TextInputFormatter>? inputFormatters;

  const CreateTextField({
    super.key,
    required this.value,
    required this.onChange,
    this.hint,
    this.number = false,
    this.keyboardType,
    this.focusNode,
    this.inputFormatters,
  });

  @override
  State<CreateTextField> createState() => _CreateTextFieldState();
}

class _CreateTextFieldState extends State<CreateTextField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(covariant CreateTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TsundokuTextField(
      controller: _controller,
      onChanged: widget.onChange,
      keyboardType:
          widget.keyboardType ?? (widget.number ? TextInputType.number : null),
      focusNode: widget.focusNode,
      inputFormatters:
          widget.inputFormatters ??
          (widget.number ? [createNumberFormatter()] : null),
      placeholder: widget.hint,
    );
  }
}
