import 'dart:typed_data';

import '../config/update_config.dart';
import '../domain/update/update_manifest.dart';
import 'app_platform.dart';

/// Trust anchors come only from the local build. No remote public key,
/// automatic enrollment, algorithm negotiation or unsigned fallback.
Future<UpdateManifest> verifyUpdateManifest(
  Uint8List envelope, {
  required UpdateEnvironment environment,
  required UpdateBuild build,
}) => UpdateManifest.verify(
  envelope,
  environment: environment,
  build: build,
  check: (keyId, payload, signature) async {
    final key = UpdateConfig.publicKeys[environment]?[keyId];
    if (key == null) return false;
    return await appChannel.invokeMethod<bool>('verifyUpdateSignature', {
          'publicKey': key,
          'payload': payload,
          'signature': signature,
        }) ==
        true;
  },
);
