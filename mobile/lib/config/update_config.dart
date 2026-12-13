/// Public endpoints only. A build chooses its environment locally.
enum UpdateEnvironment {
  production('releases'),
  test('update-test');

  const UpdateEnvironment(this.repository);
  final String repository;
}

enum UpdateBuild { release, debug }

abstract final class UpdateConfig {
  static const packageName = 'cn.bucm.campus_schedule';
  static const maxManifestBytes = 64 * 1024;
  static const maxApkBytes = 1024 * 1024 * 1024;
  static const cnbHost = 'cnb.cool';
  static const assetHost = 'asset.cnb.cool';
  static const githubProject = 'zhihaorao8-web/bucm-campus-prototype';

  static const checkInterval = Duration(hours: 24);
  static const deadline = Duration(seconds: 12);
  static const downloadIdleTimeout = Duration(seconds: 30);
  static const progressInterval = Duration(milliseconds: 200);
  static const downloadFolder = 'app-updates-v1';
  static const recordLimit = 96 * 1024;
  // Only explicit build inputs. No defaults to a live repository or signer.
  static const channel = String.fromEnvironment('CAMPUS_UPDATE_ENV');
  static const signer = String.fromEnvironment('CAMPUS_UPDATE_SIGNER');
  static const keyId = String.fromEnvironment('CAMPUS_UPDATE_KEY_ID');
  static const spki = String.fromEnvironment('CAMPUS_UPDATE_SPKI');
  static const publicKeys = <UpdateEnvironment, Map<String, String>>{
    if (channel == 'test' && keyId != '' && spki != '')
      UpdateEnvironment.test: {keyId: spki},
    if (channel == 'production' && keyId != '' && spki != '')
      UpdateEnvironment.production: {keyId: spki},
  };
}
