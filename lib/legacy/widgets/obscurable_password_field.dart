import 'package:flutter/material.dart';
import 'package:moonbase_skeleton/core/presentation/unfocus_on_tap_outside.dart';

/// Password field that starts hidden. The eye shows the text and does not
/// submit the form.
class ObscurablePasswordField extends StatefulWidget {
  const ObscurablePasswordField({
    super.key,
    required this.controller,
    this.onChanged,
    this.onSubmitted,
    this.validator,
    this.autofillHints = const [AutofillHints.password],
  });

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;
  final Iterable<String> autofillHints;

  @override
  State<ObscurablePasswordField> createState() =>
      _ObscurablePasswordFieldState();
}

class _ObscurablePasswordFieldState extends State<ObscurablePasswordField> {
  bool _obscured = true;

  void _toggle() => setState(() => _obscured = !_obscured);

  InputDecoration get _decoration => InputDecoration(
        labelText: 'Password',
        helperText: 'At least 6 characters',
        suffixIcon: ExcludeFocus(
          child: IconButton(
            tooltip: _obscured ? 'Show password' : 'Hide password',
            onPressed: _toggle,
            icon: Icon(
              _obscured
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final validator = widget.validator;
    if (validator != null) {
      return TextFormField(
        controller: widget.controller,
        onTapOutside: unfocusOnTapOutside,
        obscureText: _obscured,
        autofillHints: widget.autofillHints,
        decoration: _decoration,
        onChanged: widget.onChanged,
        onFieldSubmitted: widget.onSubmitted,
        validator: validator,
      );
    }
    return TextField(
      controller: widget.controller,
      onTapOutside: unfocusOnTapOutside,
      obscureText: _obscured,
      autofillHints: widget.autofillHints,
      decoration: _decoration,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
    );
  }
}
