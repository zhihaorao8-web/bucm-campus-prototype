import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/platform/school_adapter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Android app and login actions keep their channel contracts', (
    tester,
  ) async {
    final info = await appChannel.invokeMapMethod<String, dynamic>('info');
    expect(info?['name'], isNotEmpty);
    expect(info?['version'], isNotEmpty);
    expect(info?['build'], isA<int>());
    expect(info?['sdk'], isA<int>());
    expect(info?['source'], isA<String>());
    expect(await appChannel.invokeMethod<bool>('prepareWebView'), isTrue);
    final actions = CampusNativeLogin.actionsChannel;
    expect(await actions.invokeMethod('availableScanClients'), isA<Map>());
    for (final (channel, method, args, code) in [
      (appChannel, 'openProjectLink', 'other', 'UNTRUSTED_LINK'),
      (actions, 'launchScanClient', {'client': 'other'}, 'UNTRUSTED_CLIENT'),
      (actions, 'saveQrImage', {'bytes': null}, 'QR_INVALID'),
    ]) {
      await expectLater(
        channel.invokeMethod(method, args),
        throwsA(isA<PlatformException>().having((e) => e.code, 'code', code)),
      );
    }
    for (final channel in [
      appChannel,
      actions,
      CampusNativeLogin.channel,
      SchoolAdapter.channel,
    ]) {
      await expectLater(
        channel.invokeMethod('unknown'),
        throwsA(isA<MissingPluginException>()),
      );
    }
  });

  testWidgets('Android saved recovery only reads for approved CAS services', (
    tester,
  ) async {
    const login = 'https://cas.bucm.edu.cn/cas/login';
    const library = 'https://kjyy.bucm.edu.cn/';
    const classroom = 'https://qhz.bucm.edu.cn/coursePlatform/';
    const credentials = CampusCredentials(
      account: 'synthetic-account',
      password: 'synthetic-value',
    );
    String casFor(String service) =>
        '$login?service=${Uri.encodeQueryComponent(service)}';
    Future<Map<Object?, Object?>?> take(String target, String address) =>
        CampusNativeLogin.channel.invokeMapMethod<Object?, Object?>(
          'takeForRecovery',
          {'address': address, 'target': target},
        );
    Future<bool?> confirm(Object? reservation) => CampusNativeLogin.channel
        .invokeMethod<bool>('confirmRecovery', {'reservation': reservation});

    // Run on an isolated install. Preserve any pre-existing credential pair.
    expect(await CampusNativeLogin.hasSaved(), isFalse);
    expect(await take('library', casFor(library)), isNull);
    try {
      expect(await CampusNativeLogin.save(credentials), isTrue);
      expect(await CampusNativeLogin.hasSaved(), isTrue);
      for (final (target, address) in [
        ('teaching', casFor('https://jw.bucm.edu.cn/')),
        ('vpn', casFor('https://webvpn.bucm.edu.cn/')),
        ('classroom', casFor(library)),
        ('library', casFor('https://kjyy.bucm.edu.cn@invalid.example/')),
        (
          'library',
          '${casFor(library)}&service=${Uri.encodeQueryComponent(library)}',
        ),
        ('library', casFor(library).replaceFirst('https:', 'http:')),
      ]) {
        expect(await take(target, address), isNull);
      }
      for (final (target, service) in [
        ('library', library),
        ('classroom', classroom),
      ]) {
        expect(await CampusNativeLogin.hasSavedForRecovery(), isTrue);
        final pair = await take(target, casFor(service));
        expect(pair?['account'] == credentials.account, isTrue);
        expect(pair?['password'] == credentials.password, isTrue);
        expect(await CampusNativeLogin.hasSavedForRecovery(), isFalse);
        expect(await CampusNativeLogin.hasSaved(), isTrue);
        expect(await take('classroom', casFor(classroom)), isNull);
        expect(await take('library', casFor(library)), isNull);
        expect(await confirm('synthetic-wrong-id'), isFalse);
        expect(await confirm(pair?['reservation']), isTrue);
        expect(await CampusNativeLogin.hasSavedForRecovery(), isTrue);
        expect(await confirm(pair?['reservation']), isFalse);
      }
      final old = await take('library', casFor(library));
      expect(await CampusNativeLogin.save(credentials), isTrue);
      final next = await take('classroom', casFor(classroom));
      expect(await confirm(old?['reservation']), isFalse);
      expect(await take('library', casFor(library)), isNull);
      await CampusNativeLogin.clear();
      expect(await confirm(next?['reservation']), isFalse);
      expect(await CampusNativeLogin.hasSavedForRecovery(), isFalse);
      expect(await CampusNativeLogin.save(credentials), isTrue);
      // Only the dedicated, empty emulator may clear the whole WebView store.
      if (const bool.fromEnvironment('ISOLATED_LOGOUT_TEST')) {
        for (var attempt = 0; attempt < 2; attempt++) {
          await SchoolAdapter.channel.invokeMethod<void>('clearSession');
          expect(await CampusNativeLogin.hasSaved(), isFalse);
          expect(await take('classroom', casFor(classroom)), isNull);
        }
      }
    } finally {
      await CampusNativeLogin.clear();
    }
    expect(await take('library', casFor(library)), isNull);
  });

  testWidgets('Android WebView dispatches a saved login to an offline form', (
    tester,
  ) async {
    const service = 'https://qhz.bucm.edu.cn/coursePlatform/';
    final address =
        'https://cas.bucm.edu.cn/cas/login'
        '?service=${Uri.encodeQueryComponent(service)}';
    final loaded = Completer<InAppWebViewController>();
    PlatformInAppWebViewController.debugLoggingSettings.enabled = false;
    expect(await CampusNativeLogin.hasSaved(), isFalse);
    try {
      expect(
        await CampusNativeLogin.save(
          const CampusCredentials(
            account: 'synthetic-account',
            password: 'synthetic-value',
          ),
        ),
        isTrue,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InAppWebView(
              initialSettings: InAppWebViewSettings(blockNetworkLoads: true),
              initialData: InAppWebViewInitialData(
                baseUrl: WebUri(address),
                historyUrl: WebUri(address),
                data:
                    '''
<!doctype html>
<form id="loginForm" method="post" action="$address">
  <input id="un" type="text">
  <input id="pd" type="password">
  <button id="index_login_btn">Synthetic login</button>
</form>
<script>
  window.correctSubmissions = 0;
  document.getElementById('loginForm').addEventListener('submit', event => {
    event.preventDefault();
    const account = document.getElementById('un').value;
    const password = document.getElementById('pd').value;
    if (account === 'synthetic-account' && password === 'synthetic-value') {
      window.correctSubmissions++;
    }
  });
</script>
''',
              ),
              onLoadStop: (web, _) {
                if (!loaded.isCompleted) loaded.complete(web);
              },
            ),
          ),
        ),
      );
      final web = await loaded.future.timeout(const Duration(seconds: 15));
      var acceptedService = false;
      final result = await CampusNativeLogin.submitSavedRecovery(
        web,
        address: address,
        target: CampusLoginTarget.classroom,
        isCurrent: () => true,
        beforeSubmit: (value, _) => acceptedService = value == service,
      );
      expect(result, CampusRecoverySubmission.submitted);
      expect(acceptedService, isTrue);
      expect(
        await web.evaluateJavascript(source: 'window.correctSubmissions'),
        1,
      );
    } finally {
      await tester.pumpWidget(const SizedBox());
      await CampusNativeLogin.clear();
    }
  });

  testWidgets(
    'Android parses and validates a synthetic batch without a school session',
    (tester) async {
      final adapter = SchoolAdapter();
      const raw = '合成课程\n示例教师\n1-16(周)[01-02-03节]\n示例楼101室';
      final batch = await adapter.parseDom({
        'candidates': [
          {'text': raw, 'day': 1, 'rowLabel': ''},
          {'text': raw, 'day': 1, 'rowLabel': ''},
        ],
      }, '2026-2027-1');
      final courses = await adapter.validate(
        batch,
        '2026-2027-1',
        DateTime(2026, 9, 7),
      );
      expect(batch.count, 2);
      expect(courses.length, 1);
      expect(courses.single.sourceCount, 2);
      expect(courses.single.teacher, '示例教师');
      expect(courses.single.segments.length, 2);
      expect(courses.single.segments.last.start, '10:30');
      await expectLater(
        adapter.validate(batch, '2026-2027-2', DateTime(2026, 9, 7)),
        throwsA(isA<PlatformException>()),
      );
      await expectLater(
        adapter.validate(batch, '2026-2027-1', DateTime(2026, 9, 8)),
        throwsA(isA<PlatformException>()),
      );
      // Check the native allowlist too; this fails before making any request.
      await expectLater(
        SchoolAdapter.channel.invokeMethod('download', {
          'url': 'https://bucm.edu.cn.evil.example/export',
          'userAgent': '',
          'semester': '',
        }),
        throwsA(isA<PlatformException>()),
      );
    },
  );
}
