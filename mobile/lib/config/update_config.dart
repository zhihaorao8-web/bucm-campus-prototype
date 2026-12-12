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

  // No trust on first use. Provision reviewed SPKI pins separately per
  // environment before enabling networking. Never accept a key from the feed.
  static const publicKeys = <UpdateEnvironment, Map<String, String>>{};
}
