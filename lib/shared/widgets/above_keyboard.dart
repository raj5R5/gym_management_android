import 'package:flutter/widgets.dart';

/// Lifts a bottom sheet above the on-screen keyboard.
///
/// Glass sheets size themselves to their content. If the keyboard's height is
/// added as padding inside the glass, that padding fills the sheet and the
/// fields vanish behind an empty panel. Wrap the sheet here instead: the whole
/// panel moves up, and the sheet sees no keyboard inset of its own.
class AboveKeyboard extends StatelessWidget {
  const AboveKeyboard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: MediaQuery.removeViewInsets(
      context: context,
      removeBottom: true,
      child: child,
    ),
  );
}
