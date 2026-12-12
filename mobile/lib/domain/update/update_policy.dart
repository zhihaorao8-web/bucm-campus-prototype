import '../../config/update_config.dart';
import 'update_manifest.dart';

enum UpdateDecision {
  available,
  current,
  downgrade,
  incompatible,
  wrongTarget,
  replay,
}

/// [previous] is the highest accepted signed payload in the same stream.
/// Compare payloads, not ECDSA signatures (which can vary on re-signing).
UpdateDecision evaluateUpdate(
  UpdateManifest candidate, {
  required UpdateManifest? previous,
  required UpdateEnvironment environment,
  required UpdateBuild build,
  required String installedPackage,
  required String installedSigner,
  required int installedCode,
  required int sdk,
}) {
  if (installedPackage != UpdateConfig.packageName ||
      installedSigner != candidate.signerSha256 ||
      installedCode <= 0 ||
      candidate.environment != environment ||
      candidate.build != build) {
    return UpdateDecision.wrongTarget;
  }
  if (previous != null &&
      (previous.environment != environment ||
          previous.build != build ||
          previous.signerSha256 != installedSigner ||
          candidate.sequence < previous.sequence ||
          (candidate.sequence == previous.sequence &&
              previous.payloadBase64 != candidate.payloadBase64))) {
    return UpdateDecision.replay;
  }
  if (candidate.versionCode < installedCode) return UpdateDecision.downgrade;
  if (candidate.versionCode == installedCode) return UpdateDecision.current;
  if (candidate.minSdk > sdk) return UpdateDecision.incompatible;
  return UpdateDecision.available;
}

/// Network code must use these constructed URLs. Only the initial APK request
/// can follow a redirect, and only once. Browser destinations are separate.
final class UpdateSource {
  const UpdateSource(this.environment, this.build);

  final UpdateEnvironment environment;
  final UpdateBuild build;
  String get _root => '/xiaoxinger/${environment.repository}';
  Uri get feed => Uri.https(
    UpdateConfig.cnbHost,
    '$_root/-/git/raw/main/android/${build == UpdateBuild.release ? 'latest' : 'debug'}.json',
  );

  String _tag(UpdateManifest m) {
    if (m.build != build || m.environment != environment) {
      throw const FormatException('Wrong update stream');
    }
    return 'v${m.versionName}${environment == UpdateEnvironment.test ? '-test' : ''}';
  }

  Uri download(UpdateManifest m) => Uri.https(
    UpdateConfig.cnbHost,
    '$_root/-/releases/download/${_tag(m)}/${m.fileName}',
  );
  Uri releasePage(UpdateManifest m) =>
      Uri.https(UpdateConfig.cnbHost, '$_root/-/releases/tag/${_tag(m)}');
  Uri get githubPage =>
      Uri.https('github.com', '/${UpdateConfig.githubProject}/releases');

  Uri redirect(
    UpdateManifest m, {
    required Uri from,
    required String location,
  }) {
    // Validate the original Location before URI normalization. An opaque
    // object path is authorized only by the exact CNB attachment response.
    final asset = RegExp(
      '^https://${RegExp.escape(UpdateConfig.assetHost)}'
      r'(?::443)?/assets/t/[a-zA-Z0-9_-]{27}$',
    );
    if (from.toString() != download(m).toString() ||
        !asset.hasMatch(location)) {
      throw const FormatException('Untrusted update redirect');
    }
    return Uri.parse(location);
  }
}
