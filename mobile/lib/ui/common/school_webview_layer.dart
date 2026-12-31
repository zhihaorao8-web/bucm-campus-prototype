import 'package:flutter/widgets.dart';

/// Keep the same school document laid out and running under a native form
/// or loading view. An opaque Flutter cover alone can fade separately from
/// the Android platform view during a route transition.
class SchoolWebViewLayer extends StatelessWidget {
  const SchoolWebViewLayer({
    super.key,
    required this.covered,
    required this.child,
  });

  final bool covered;
  final Widget child;

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: covered,
    child: ExcludeSemantics(
      excluding: covered,
      child: ExcludeFocus(
        excluding: covered,
        child: IgnorePointer(ignoring: covered, child: child),
      ),
    ),
  );
}
