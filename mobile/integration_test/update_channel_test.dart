import 'dart:convert';

import 'package:campus_schedule/config/update_config.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/platform/update_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('isolated debug build uses pinned P-256 and own APK identity', (
    tester,
  ) async {
    final client = UpdateClient();
    final identity = (await client.identity())!;
    expect(identity.source.environment, UpdateEnvironment.test);
    expect(identity.source.build, UpdateBuild.debug);
    expect(identity.version, isNotEmpty);
    expect(identity.code, isPositive);
    expect(identity.sdk, greaterThanOrEqualTo(26));
    final bytes = base64Decode(const String.fromEnvironment('U2_SAMPLE'));
    final manifest = await client.verify(identity.source, bytes);
    expect(manifest.signerSha256, identity.signer);
    final data = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final sig = base64Decode(data['signature'] as String);
    sig.last ^= 1;
    data['signature'] = base64Encode(sig);
    await expectLater(
      client.verify(identity.source, utf8.encode(jsonEncode(data))),
      throwsFormatException,
    );
    expect(
      await appChannel.invokeMethod<bool>('validateUpdateKey', 'invalid'),
      isFalse,
    );
    for (final bad in [
      'https://cnb.cool/another',
      '${identity.source.releasePage(manifest)}?next=other',
      'http://github.com/zhihaorao8-web/bucm-campus-prototype/releases',
    ]) {
      await expectLater(
        appChannel.invokeMethod<void>('openUpdatePage', bad),
        throwsA(
          isA<PlatformException>().having(
            (e) => e.code,
            'code',
            'UNTRUSTED_LINK',
          ),
        ),
      );
    }
  });
}
