import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../config/runtime_config.dart';

bool _webViewDebuggingDisabled = false;
Future<void>? _webViewPreparation;

bool get isWebViewDebuggingDisabled => _webViewDebuggingDisabled;

@visibleForTesting
Future<void> Function()? debugWebViewPrepareHandler;

@visibleForTesting
void debugResetWebViewDebuggingGuard() {
  _webViewDebuggingDisabled = false;
  _webViewPreparation = null;
  debugWebViewPrepareHandler = null;
}

Future<void> ensureWebViewDebuggingDisabled() {
  if (_webViewDebuggingDisabled) return Future<void>.value();
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    _webViewDebuggingDisabled = true;
    return Future<void>.value();
  }

  final inFlight = _webViewPreparation;
  if (inFlight != null) return inFlight;

  final prepare = debugWebViewPrepareHandler;
  late final Future<void> preparation;
  preparation =
      Future<void>.microtask(() async {
        if (prepare != null) {
          await prepare();
        } else {
          const channel = MethodChannel(AppChannels.app);
          if (await channel.invokeMethod<bool>('prepareWebView') != true) {
            throw StateError('Android did not confirm WebView preparation');
          }
        }
        if (identical(_webViewPreparation, preparation)) {
          _webViewDebuggingDisabled = true;
        }
      }).whenComplete(() {
        if (identical(_webViewPreparation, preparation)) {
          _webViewPreparation = null;
        }
      });
  return _webViewPreparation = preparation;
}

/// Delays construction of the WebView until the platform guard succeeds.
class RestrictedWebViewGate extends StatefulWidget {
  const RestrictedWebViewGate({
    super.key,
    required this.builder,
    this.placeholder,
    this.errorBuilder,
  });

  final WidgetBuilder builder;
  final Widget? placeholder;
  final Widget Function(BuildContext context, Object error)? errorBuilder;

  @override
  State<RestrictedWebViewGate> createState() => _RestrictedWebViewGateState();
}

class _RestrictedWebViewGateState extends State<RestrictedWebViewGate> {
  Object? _error;

  @override
  void initState() {
    super.initState();
    if (isWebViewDebuggingDisabled) return;
    final preparation = ensureWebViewDebuggingDisabled();
    if (isWebViewDebuggingDisabled) return;
    preparation.then(
      (_) {
        if (mounted) setState(() {});
      },
      onError: (Object error) {
        if (mounted) setState(() => _error = error);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null && widget.errorBuilder != null) {
      return widget.errorBuilder!(context, error);
    }
    if (error == null && isWebViewDebuggingDisabled) {
      return widget.builder(context);
    }
    return widget.placeholder ?? const SizedBox.shrink();
  }
}

/// Shared settings for school WebViews. Each feature supplies its own
/// navigation and new-window handlers.
InAppWebViewSettings restrictedWebViewSettings({
  UserPreferredContentMode preferredContentMode =
      UserPreferredContentMode.RECOMMENDED,
  bool supportMultipleWindows = false,
  bool? useOnDownloadStart,
  bool cacheEnabled = true,
  bool javaScriptCanOpenWindowsAutomatically = false,
  bool saveFormData = false,
}) => InAppWebViewSettings(
  preferredContentMode: preferredContentMode,
  javaScriptEnabled: true,
  domStorageEnabled: true,
  useShouldOverrideUrlLoading: true,
  useWideViewPort: true,
  loadWithOverviewMode: true,
  supportZoom: true,
  builtInZoomControls: true,
  displayZoomControls: false,
  supportMultipleWindows: supportMultipleWindows,
  useOnDownloadStart: useOnDownloadStart,
  javaScriptCanOpenWindowsAutomatically: javaScriptCanOpenWindowsAutomatically,
  allowFileAccess: false,
  allowContentAccess: false,
  allowFileAccessFromFileURLs: false,
  allowUniversalAccessFromFileURLs: false,
  thirdPartyCookiesEnabled: false,
  cacheEnabled: cacheEnabled,
  saveFormData: saveFormData,
  isInspectable: false,
  mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
);

Future<ServerTrustAuthResponse> cancelWebViewServerTrust(
  InAppWebViewController web,
  URLAuthenticationChallenge challenge,
) async =>
    ServerTrustAuthResponse(action: ServerTrustAuthResponseAction.CANCEL);

Future<PermissionResponse> denyWebViewPermission(
  InAppWebViewController web,
  PermissionRequest request,
) async => PermissionResponse(
  resources: request.resources,
  action: PermissionResponseAction.DENY,
);

/// The timetable importer toggles popup JavaScript during an active import.
/// Keep this update payload identical to the existing plugin settings update.
Future<void>? setImportWebViewPopups(
  InAppWebViewController? web,
  bool enabled,
) => web?.setSettings(
  settings: InAppWebViewSettings(
    javaScriptCanOpenWindowsAutomatically: enabled,
  ),
);
