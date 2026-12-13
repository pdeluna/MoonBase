import 'package:flutter/widgets.dart';

/// Closes the keyboard when a tap lands outside a text field.
///
/// iOS has no system back control for this keyboard. Android still dismisses
/// from the system navigation bar; this is the extra tap-outside path.
void unfocusOnTapOutside(PointerDownEvent _) {
  FocusManager.instance.primaryFocus?.unfocus();
}
