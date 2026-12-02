import 'package:flutter_inappwebview/flutter_inappwebview.dart';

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
