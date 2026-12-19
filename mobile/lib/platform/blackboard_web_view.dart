import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../application/blackboard_controller.dart';
import '../domain/blackboard.dart';
import 'blackboard_navigation.dart' as bb;
import 'blackboard_session.dart';
import 'restricted_webview.dart';

/// Mounted only after an explicit connection. Use the app's school WebView
/// profile. Never switch to incognito or clear other modules' cookies here.
class BlackboardWebView extends StatefulWidget {
  const BlackboardWebView({super.key, required this.controller});

  final BlackboardController controller;

  @override
  State<BlackboardWebView> createState() => _BlackboardWebViewState();
}

class _BlackboardWebViewState extends State<BlackboardWebView>
    with WidgetsBindingObserver {
  BlackboardSession? _session;
  int _document = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session?.invalidate();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted) {
      widget.controller.foreground(state == AppLifecycleState.resumed);
    }
  }

  void _failed(BlackboardIssue issue) {
    final session = _session;
    if (!mounted || session == null) return;
    ++_document;
    widget.controller.failed(session, issue);
  }

  void _loading(WebUri? url) {
    final session = _session;
    if (!mounted || session == null) return;
    if (!bb.permitted(url?.toString())) {
      _failed(BlackboardIssue.restricted);
      return;
    }
    ++_document;
    widget.controller.loading(session);
  }

  Future<void> _loaded(InAppWebViewController web, WebUri? url) async {
    final session = _session;
    if (!mounted || session == null) return;
    final revision = _document;
    try {
      final current = await web.getUrl();
      if (!mounted ||
          revision != _document ||
          current?.toString() != url?.toString()) {
        return;
      }
      if (!bb.permitted(current?.toString())) {
        _failed(BlackboardIssue.restricted);
        return;
      }
      widget.controller.loaded(session);
    } catch (_) {
      if (revision == _document) _failed(BlackboardIssue.network);
    }
  }

  @override
  Widget build(BuildContext context) => InAppWebView(
    initialUrlRequest: URLRequest(url: WebUri(bb.entry)),
    initialSettings: restrictedWebViewSettings(cacheEnabled: false)
      ..useShouldInterceptRequest = true,
    onWebViewCreated: (web) {
      if (!mounted) return;
      final owner = widget.controller;
      final session = _session = BlackboardSession.web(web);
      owner.attach(session, (destination) async {
        if (!mounted ||
            !owner.owns(session) ||
            WidgetsBinding.instance.lifecycleState !=
                AppLifecycleState.resumed) {
          return;
        }
        await web.loadUrl(
          urlRequest: URLRequest(url: WebUri(destination.toString())),
        );
      });
    },
    onReceivedServerTrustAuthRequest: cancelWebViewServerTrust,
    onPermissionRequest: denyWebViewPermission,
    shouldInterceptRequest: (_, request) async {
      final main = request.isForMainFrame == true;
      if ((main && !bb.permitted(request.url.toString())) ||
          bb.blocksAssessment(request.url)) {
        if (main) _failed(BlackboardIssue.restricted);
        return WebResourceResponse(
          contentType: 'text/plain',
          data: Uint8List(0),
        );
      }
      return null;
    },
    shouldOverrideUrlLoading: (_, action) async {
      final url = action.request.url;
      if (action.isForMainFrame
          ? bb.permitted(url?.toString())
          : (url != null && !bb.blocksAssessment(url))) {
        return NavigationActionPolicy.ALLOW;
      }
      if (action.isForMainFrame) _failed(BlackboardIssue.restricted);
      return NavigationActionPolicy.CANCEL;
    },
    onLoadStart: (_, url) => _loading(url),
    onUpdateVisitedHistory: (_, url, _) {
      final session = _session;
      if (!mounted || session == null) return;
      if (!bb.permitted(url?.toString())) {
        _failed(BlackboardIssue.restricted);
        return;
      }
      widget.controller.historyChanged(session);
    },
    onLoadStop: _loaded,
    onReceivedHttpError: (_, request, response) {
      if (request.isForMainFrame == true) {
        _failed(switch (response.statusCode) {
          401 => BlackboardIssue.authentication,
          403 => BlackboardIssue.restricted,
          504 => BlackboardIssue.gateway,
          _ => BlackboardIssue.network,
        });
      }
    },
    onReceivedError: (_, request, _) {
      if (request.isForMainFrame == true) _failed(BlackboardIssue.network);
    },
  );
}
