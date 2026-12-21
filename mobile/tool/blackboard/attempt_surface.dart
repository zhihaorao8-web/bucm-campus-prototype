import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Minimal full-viewport HTML fixture with a single centered link and no
/// scripts or external resources.
const String attemptCatalogHtml = '''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<style>
html,body{margin:0;width:100%;height:100%;}
#open{display:flex;align-items:center;justify-content:center;width:100%;min-height:100vh;min-height:100dvh;box-sizing:border-box;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left);font:600 24px/1.2 sans-serif;text-align:center;}
</style>
</head>
<body>
<a id="open" href="/rules" target="_blank">Open fixture</a>
</body>
</html>
''';

/// Minimal safe-area host for a caller-owned WebView during touch verification.
Widget attemptSurface(ValueListenable<Widget?> child) => Directionality(
  textDirection: TextDirection.ltr,
  child: Builder(
    builder: (context) {
      final body = SafeArea(
        child: ValueListenableBuilder<Widget?>(
          valueListenable: child,
          builder: (_, value, _) => value == null
              ? const SizedBox.expand()
              : SizedBox.expand(child: value),
        ),
      );
      if (MediaQuery.maybeOf(context) != null) {
        return body;
      }
      return MediaQuery.fromView(view: View.of(context), child: body);
    },
  ),
);
