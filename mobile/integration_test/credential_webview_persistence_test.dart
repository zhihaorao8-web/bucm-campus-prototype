import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File, pid;

import 'package:campus_schedule/config/storage_policy.dart';
import 'package:campus_schedule/data/local_files.dart';
import 'package:campus_schedule/data/schedule_repository.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/platform/restricted_webview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

/// Opt-in compile guard. Defaults to false so accidental test invocations on a
/// real install never save credentials, clear credentials, or wipe WebView data.
const _isolatedEmulator = bool.fromEnvironment('P4_1_ISOLATED_EMULATOR');

/// RFC 2606 reserved non-routable test origin; every request is intercepted
/// offline via [InAppWebView.shouldInterceptRequest]. No school URL is loaded.
const _syntheticHost = 'p4-1.synthetic.invalid';
const _syntheticOrigin = 'https://$_syntheticHost';
const _harnessDirName = 'p4_1_harness';
const _requestFileName = 'stage_request.json';
const _resultFileName = 'stage_result.json';
const _reservationFileName = 'last_reservation.txt';

/// Pure URI arguments for CredentialChannel.allowsCredentialRecovery validation
/// (parsed locally in Java; never loaded in WebView or sent over the network).
const _casLogin = 'https://cas.bucm.edu.cn/cas/login';
const _libraryService = 'https://kjyy.bucm.edu.cn/';
const _classroomService = 'https://qhz.bucm.edu.cn/coursePlatform/';
const _teachingService = 'https://jw.bucm.edu.cn/';
const _vpnService = 'https://webvpn.bucm.edu.cn/';

String _casFor(String service) =>
    '$_casLogin?service=${Uri.encodeQueryComponent(service)}';

CampusCredentials _syntheticCredentials(String nonce, int version) =>
    CampusCredentials(
      account: 'p41-syn-$nonce-v$version',
      password: 'p41-syn-$nonce-v$version-val',
    );

String _normalCookieName(String tag) => 'p4_1_normal_$tag';
String _normalStorageKey(String tag) => 'p4_1_normal_ls_$tag';
String _earlyCookieName(String tag) => 'p4_1_early_$tag';
String _earlyStorageKey(String tag) => 'p4_1_early_ls_$tag';
String _markerValue(String nonce, String kind, String tag) =>
    'm-$nonce-$kind-$tag';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  var autoPopAfterSuite = false;

  tearDownAll(() async {
    if (autoPopAfterSuite) {
      // Trigger Activity.finish() after testWidgets teardown completes so the
      // normal-close path runs onPause -> onStop -> onDestroy cleanly.
      await SystemNavigator.pop();
    }
  });

  testWidgets(
    'P4.1 cross-process synthetic Keystore and WebView persistence stage',
    (tester) async {
      PlatformInAppWebViewController.debugLoggingSettings.enabled = false;
      if (!_isolatedEmulator) {
        debugPrint(
          'P4_1_STAGE_SKIPPED reason=compile_guard_disabled '
          'hint=pass_--dart-define=P4_1_ISOLATED_EMULATOR=true_on_empty_emulator',
        );
        return;
      }

      final harnessDir = await _harnessDirectory();
      final requestFile = File('${harnessDir.path}/$_requestFileName');
      if (!requestFile.existsSync()) {
        debugPrint(
          'P4_1_STAGE_SKIPPED reason=missing_stage_request '
          'dir=${harnessDir.path}',
        );
        return;
      }

      final rawRequest = jsonDecode(await requestFile.readAsString());
      if (rawRequest is! Map<String, dynamic> ||
          rawRequest['isolatedSyntheticRun'] != true) {
        throw StateError(
          'Refusing to run P4.1 stage without isolatedSyntheticRun=true.',
        );
      }

      final request = _StageRequest.fromJson(rawRequest);
      autoPopAfterSuite = request.autoPop;
      final startedAt = DateTime.now().toUtc();
      final assertions = <String, Object?>{};
      final webViewContrast = <String, Object?>{};
      String? failureSummary;

      try {
        await _waitForForegroundResumed(tester);
        await ensureWebViewDebuggingDisabled();
        assertions['webViewPrepared'] = true;

        switch (request.stage) {
          case 'preflight':
            await _runPreflight(assertions);
          case 'cycle_write':
            await _runCycleWrite(tester, request, assertions, webViewContrast);
          case 'cycle_verify_ready_and_take':
            await _runCycleVerifyReadyAndTake(
              tester,
              request,
              harnessDir,
              assertions,
              webViewContrast,
            );
          case 'cycle_verify_paused':
            await _runCycleVerifyPaused(harnessDir, assertions);
          case 'credential_clear_separation':
            await _runCredentialClearSeparation(tester, request, assertions);
          case 'verify_cred_clear_and_logout':
            await _runVerifyCredClearAndLogout(tester, request, assertions);
          case 'verify_after_logout':
            await _runVerifyAfterLogout(
              tester,
              request,
              harnessDir,
              assertions,
            );
          default:
            throw ArgumentError.value(
              request.stage,
              'stage',
              'Unsupported P4.1 stage',
            );
        }
      } catch (error) {
        failureSummary = '${error.runtimeType}: $error';
        rethrow;
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        final result = <String, Object?>{
          'schema': 1,
          'runId': request.runId,
          'stage': request.stage,
          'cycleTag': request.cycleTag,
          'dartPid': pid,
          'startedUtc': startedAt.toIso8601String(),
          'finishedUtc': DateTime.now().toUtc().toIso8601String(),
          'status': failureSummary == null ? 'passed' : 'failed',
          'error': ?failureSummary,
          'assertions': assertions,
          if (webViewContrast.isNotEmpty) 'webViewContrast': webViewContrast,
        };
        await _writeAtomicResult(harnessDir, result);
        debugPrint(
          'P4_1_STAGE_DONE stage=${request.stage} tag=${request.cycleTag} '
          'status=${result['status']}',
        );
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

class _StageRequest {
  const _StageRequest({
    required this.runId,
    required this.stage,
    required this.markerNonce,
    required this.cycleTag,
    required this.credVersion,
    required this.takeTarget,
    required this.autoPop,
  });

  factory _StageRequest.fromJson(Map<String, dynamic> json) {
    final runId = json['runId'];
    final stage = json['stage'];
    final markerNonce = json['markerNonce'];
    if (runId is! String ||
        runId.isEmpty ||
        stage is! String ||
        stage.isEmpty ||
        markerNonce is! String ||
        markerNonce.isEmpty) {
      throw const FormatException('Invalid P4.1 stage_request.json fields.');
    }
    final cycleTag = json['cycleTag'];
    final credVersion = json['credVersion'];
    final takeTarget = json['takeTarget'];
    return _StageRequest(
      runId: runId,
      stage: stage,
      markerNonce: markerNonce,
      cycleTag: cycleTag is String ? cycleTag : '',
      credVersion: credVersion is int ? credVersion : 1,
      takeTarget: takeTarget is String ? takeTarget : 'library',
      autoPop: json['autoPop'] == true,
    );
  }

  final String runId;
  final String stage;
  final String markerNonce;
  final String cycleTag;
  final int credVersion;
  final String takeTarget;
  final bool autoPop;
}

Future<Directory> _harnessDirectory() async {
  final supportDir = await getApplicationSupportDirectory();
  final dir = Directory('${supportDir.path}/$_harnessDirName');
  await dir.create(recursive: true);
  return dir;
}

Future<void> _writeAtomicResult(
  Directory harnessDir,
  Map<String, Object?> payload,
) async {
  final target = File('${harnessDir.path}/$_resultFileName');
  final temp = File('${harnessDir.path}/$_resultFileName.tmp');
  await temp.writeAsString('${jsonEncode(payload)}\n', flush: true);
  if (target.existsSync()) {
    await target.delete();
  }
  await temp.rename(target.path);
}

Future<void> _waitForForegroundResumed(WidgetTester tester) async {
  final binding = WidgetsBinding.instance;
  for (var attempt = 0; attempt < 80; attempt++) {
    if (binding.lifecycleState == AppLifecycleState.resumed) {
      return;
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
  // Even if lifecycleState remained null on cold start, MainActivity.onResume
  // runs alongside the first frame; pump once more before channel calls.
  await tester.pump(const Duration(milliseconds: 200));
}

Future<Map<Object?, Object?>?> _take(String target, String address) =>
    CampusNativeLogin.channel.invokeMapMethod<Object?, Object?>(
      'takeForRecovery',
      {'address': address, 'target': target},
    );

Future<bool?> _confirm(Object? reservation) => CampusNativeLogin.channel
    .invokeMethod<bool>('confirmRecovery', {'reservation': reservation});

Future<void> _writePrivateReservation(
  Directory harnessDir,
  String reservation,
) async {
  final file = File('${harnessDir.path}/$_reservationFileName');
  final temp = File('${harnessDir.path}/$_reservationFileName.tmp');
  await temp.writeAsString(reservation, flush: true);
  if (file.existsSync()) {
    await file.delete();
  }
  await temp.rename(file.path);
}

Future<String> _readPrivateReservation(Directory harnessDir) async {
  final file = File('${harnessDir.path}/$_reservationFileName');
  if (!file.existsSync()) {
    throw StateError('Missing private reservation file from prior stage.');
  }
  final value = (await file.readAsString()).trim();
  if (value.isEmpty) {
    throw StateError('Private reservation file is empty.');
  }
  return value;
}

Future<void> _deletePrivateReservation(Directory harnessDir) async {
  final file = File('${harnessDir.path}/$_reservationFileName');
  if (file.existsSync()) {
    await file.delete();
  }
}

Future<void> _runPreflight(Map<String, Object?> assertions) async {
  final hasSaved = await CampusNativeLogin.hasSaved();
  if (hasSaved) {
    throw StateError(
      'Preflight aborted: install already has saved credentials. '
      'Use a brand-new empty emulator only.',
    );
  }
  final scheduleFile = await applicationFile(StoragePolicy.scheduleFile);
  final scheduleBackup = File('${scheduleFile.path}.backup');
  if (await scheduleFile.exists() || await scheduleBackup.exists()) {
    throw StateError(
      'Preflight aborted: existing schedule file detected. '
      'Refusing to overwrite; use a brand-new empty emulator only.',
    );
  }
  final hasReady = await CampusNativeLogin.hasSavedForRecovery();
  expect(hasSaved, isFalse);
  expect(hasReady, isFalse);
  expect(await _take('library', _casFor(_libraryService)), isNull);
  expect(await _take('classroom', _casFor(_classroomService)), isNull);

  final cookies = await CookieManager.instance().getCookies(
    url: WebUri('$_syntheticOrigin/'),
  );
  final leftoverP41 = cookies
      .where((cookie) => cookie.name.startsWith('p4_1_'))
      .length;
  expect(leftoverP41, 0);

  assertions['initialHasSaved'] = false;
  assertions['initialHasReadySaved'] = false;
  assertions['initialScheduleFileExists'] = false;
  assertions['initialP41CookieCount'] = leftoverP41;
}

Future<void> _runCycleWrite(
  WidgetTester tester,
  _StageRequest request,
  Map<String, Object?> assertions,
  Map<String, Object?> webViewContrast,
) async {
  final tag = request.cycleTag;
  expect(tag, isNotEmpty);

  // 1. Save synthetic READY credentials in Android Keystore.
  final creds = _syntheticCredentials(request.markerNonce, request.credVersion);
  expect(await CampusNativeLogin.save(creds), isTrue);
  expect(await CampusNativeLogin.hasSaved(), isTrue);
  expect(await CampusNativeLogin.hasSavedForRecovery(), isTrue);
  assertions['readySaved'] = true;
  assertions['hasSavedAfterSave'] = true;
  assertions['hasReadySavedAfterSave'] = true;

  // 2. Normal WebView load (runs FIRST): reaches onLoadStop, where
  //    InAppWebViewClient.onPageFinished calls CookieManager.flush().
  final normalCookie = _normalCookieName(tag);
  final normalLs = _normalStorageKey(tag);
  final normalVal = _markerValue(request.markerNonce, 'normal', tag);
  final normalResult = await _writeSyntheticWebViewMarker(
    tester,
    path: '/normal-$tag',
    cookieName: normalCookie,
    storageKey: normalLs,
    value: normalVal,
    earlyExitBeforeLoadStop: false,
  );
  expect(normalResult.inMemoryCookieWritten, isTrue);
  expect(normalResult.inMemoryStorageWritten, isTrue);
  expect(normalResult.loadStopFired, isTrue);

  // 3. Early-exit WebView load (runs LAST so no subsequent onLoadStop flushes
  //    CookieManager!): writes via page JS, waits only for onPageCommitVisible,
  //    verifies in-memory write while onLoadStop is still false, then unmounts
  //    immediately (matching CampusLoginPage early pop on onPageCommitVisible).
  final earlyCookie = _earlyCookieName(tag);
  final earlyLs = _earlyStorageKey(tag);
  final earlyVal = _markerValue(request.markerNonce, 'early', tag);
  final earlyResult = await _writeSyntheticWebViewMarker(
    tester,
    path: '/early-$tag',
    cookieName: earlyCookie,
    storageKey: earlyLs,
    value: earlyVal,
    earlyExitBeforeLoadStop: true,
  );
  expect(earlyResult.commitVisibleFired, isTrue);
  expect(earlyResult.inMemoryCookieWritten, isTrue);
  expect(earlyResult.inMemoryStorageWritten, isTrue);
  expect(earlyResult.loadStopFired, isFalse);

  webViewContrast['writeNormalLoadStopFired'] = normalResult.loadStopFired;
  webViewContrast['writeNormalInMemoryCookie'] =
      normalResult.inMemoryCookieWritten;
  webViewContrast['writeNormalInMemoryStorage'] =
      normalResult.inMemoryStorageWritten;
  webViewContrast['writeEarlyCommitVisibleFired'] =
      earlyResult.commitVisibleFired;
  webViewContrast['writeEarlyLoadStopFired'] = earlyResult.loadStopFired;
  webViewContrast['writeEarlyInMemoryCookie'] =
      earlyResult.inMemoryCookieWritten;
  webViewContrast['writeEarlyInMemoryStorage'] =
      earlyResult.inMemoryStorageWritten;
}

Future<void> _runCycleVerifyReadyAndTake(
  WidgetTester tester,
  _StageRequest request,
  Directory harnessDir,
  Map<String, Object?> assertions,
  Map<String, Object?> webViewContrast,
) async {
  final tag = request.cycleTag;
  expect(tag, isNotEmpty);

  final normalCookie = _normalCookieName(tag);
  final normalLs = _normalStorageKey(tag);
  final normalVal = _markerValue(request.markerNonce, 'normal', tag);
  final earlyCookie = _earlyCookieName(tag);
  final earlyLs = _earlyStorageKey(tag);
  final earlyVal = _markerValue(request.markerNonce, 'early', tag);

  // 1. Read CookieManager FIRST before loading any page that could flush.
  final cmCookies = await CookieManager.instance().getCookies(
    url: WebUri('$_syntheticOrigin/'),
  );
  final cmNormalFound = cmCookies.any(
    (c) => c.name == normalCookie && c.value?.toString() == normalVal,
  );
  final cmEarlyFound = cmCookies.any(
    (c) => c.name == earlyCookie && c.value?.toString() == earlyVal,
  );

  // 2. Read-only WebView probe to check document.cookie and localStorage.
  final probe = await _probeSyntheticWebView(
    tester,
    cookieNames: [normalCookie, earlyCookie],
    storageKeys: [normalLs, earlyLs],
  );
  final normalCookieSurvived = probe.cookies[normalCookie] == normalVal;
  final normalStorageSurvived = probe.storage[normalLs] == normalVal;
  final earlyCookieSurvived = probe.cookies[earlyCookie] == earlyVal;
  final earlyStorageSurvived = probe.storage[earlyLs] == earlyVal;

  webViewContrast['cookieManagerNormalFound'] = cmNormalFound;
  webViewContrast['cookieManagerEarlyFound'] = cmEarlyFound;
  webViewContrast['normalCookieSurvived'] = normalCookieSurvived;
  webViewContrast['normalStorageSurvived'] = normalStorageSurvived;
  webViewContrast['earlyCookieSurvived'] = earlyCookieSurvived;
  webViewContrast['earlyStorageSurvived'] = earlyStorageSurvived;

  // Normal load (onLoadStop -> flush) must persist across process exit/reboot.
  expect(cmNormalFound, isTrue);
  expect(normalCookieSurvived, isTrue);
  expect(normalStorageSurvived, isTrue);

  // 3. Verify Keystore READY record survived across process exit/reboot.
  expect(await CampusNativeLogin.hasSaved(), isTrue);
  expect(await CampusNativeLogin.hasSavedForRecovery(), isTrue);
  assertions['readySurvived'] = true;

  // Unapproved targets and malformed URIs must return null and keep READY.
  for (final (target, address) in [
    ('teaching', _casFor(_teachingService)),
    ('vpn', _casFor(_vpnService)),
    ('classroom', _casFor(_libraryService)),
    ('library', _casFor(_classroomService)),
    ('library', _casFor('https://kjyy.bucm.edu.cn@invalid.example/')),
    (
      'library',
      '${_casFor(_libraryService)}&service=${Uri.encodeQueryComponent(_libraryService)}',
    ),
    ('library', _casFor(_libraryService).replaceFirst('https:', 'http:')),
  ]) {
    expect(await _take(target, address), isNull);
  }
  expect(await CampusNativeLogin.hasSavedForRecovery(), isTrue);
  assertions['unapprovedTargetsRejectedWithoutPausing'] = true;

  // 4. Take credentials for the cycle's approved target -> transitions to PAUSED.
  final takeService = request.takeTarget == 'classroom'
      ? _classroomService
      : _libraryService;
  final expectedCreds = _syntheticCredentials(
    request.markerNonce,
    request.credVersion,
  );
  final taken = await _take(request.takeTarget, _casFor(takeService));
  final accountMatched = taken?['account'] == expectedCreds.account;
  final passwordMatched = taken?['password'] == expectedCreds.password;
  final reservation = taken?['reservation'];
  final hasReservation = reservation is String && reservation.isNotEmpty;

  expect(accountMatched, isTrue);
  expect(passwordMatched, isTrue);
  expect(hasReservation, isTrue);
  await _writePrivateReservation(harnessDir, reservation as String);

  // Immediately verify PAUSED state in-process; leave PAUSED for next exit!
  expect(await CampusNativeLogin.hasSaved(), isTrue);
  expect(await CampusNativeLogin.hasSavedForRecovery(), isFalse);
  expect(await _take('library', _casFor(_libraryService)), isNull);
  expect(await _take('classroom', _casFor(_classroomService)), isNull);
  expect(await _confirm('synthetic-wrong-id'), isFalse);

  assertions['takeTarget'] = request.takeTarget;
  assertions['decryptedAccountMatched'] = accountMatched;
  assertions['decryptedPasswordMatched'] = passwordMatched;
  assertions['reservationReceived'] = hasReservation;
  assertions['pausedImmediatelyAfterTake'] = true;
  assertions['sameProcessRepeatAndCrossServiceBlocked'] = true;
}

Future<void> _runCycleVerifyPaused(
  Directory harnessDir,
  Map<String, Object?> assertions,
) async {
  // After process exit/reboot: PAUSED must persist; both approved services
  // must be blocked; old pre-exit reservation must fail confirmation.
  expect(await CampusNativeLogin.hasSaved(), isTrue);
  expect(await CampusNativeLogin.hasSavedForRecovery(), isFalse);
  expect(await _take('library', _casFor(_libraryService)), isNull);
  expect(await _take('classroom', _casFor(_classroomService)), isNull);

  final staleReservation = await _readPrivateReservation(harnessDir);
  final staleConfirmAccepted = await _confirm(staleReservation);
  final wrongConfirmAccepted = await _confirm('synthetic-wrong-id');
  expect(staleConfirmAccepted, isFalse);
  expect(wrongConfirmAccepted, isFalse);

  // Confirm failed confirmations did not unlock the paused record.
  expect(await CampusNativeLogin.hasSaved(), isTrue);
  expect(await CampusNativeLogin.hasSavedForRecovery(), isFalse);
  expect(await _take('library', _casFor(_libraryService)), isNull);
  expect(await _take('classroom', _casFor(_classroomService)), isNull);

  assertions['pausedSurvivedCrossProcess'] = true;
  assertions['libraryBlockedWhilePaused'] = true;
  assertions['classroomBlockedWhilePaused'] = true;
  assertions['staleConfirmRejected'] = staleConfirmAccepted == false;
  assertions['wrongConfirmRejected'] = wrongConfirmAccepted == false;
}

Future<void> _runCredentialClearSeparation(
  WidgetTester tester,
  _StageRequest request,
  Map<String, Object?> assertions,
) async {
  // 1. Replacement invalidation: saving a new pair invalidates prior reservation.
  final vA = _syntheticCredentials(request.markerNonce, request.credVersion);
  final vB = _syntheticCredentials(
    request.markerNonce,
    request.credVersion + 1,
  );
  expect(await CampusNativeLogin.save(vA), isTrue);
  final takeA = await _take('library', _casFor(_libraryService));
  final resA = takeA?['reservation'];
  expect(resA, isA<String>());

  expect(await CampusNativeLogin.save(vB), isTrue);
  final takeB = await _take('classroom', _casFor(_classroomService));
  final resB = takeB?['reservation'];
  expect(resB, isA<String>());

  expect(await _confirm(resA), isFalse);
  expect(await _confirm(resB), isTrue);
  expect(await _confirm(resB), isFalse);
  expect(await CampusNativeLogin.hasSavedForRecovery(), isTrue);
  assertions['replacementInvalidatedOldReservation'] = true;
  assertions['duplicateConfirmRejected'] = true;

  // 2. Write a flushed synthetic WebView marker for separation checks.
  final sepCookie = _normalCookieName('sep');
  final sepLs = _normalStorageKey('sep');
  final sepVal = _markerValue(request.markerNonce, 'normal', 'sep');
  final writeRes = await _writeSyntheticWebViewMarker(
    tester,
    path: '/normal-sep',
    cookieName: sepCookie,
    storageKey: sepLs,
    value: sepVal,
    earlyExitBeforeLoadStop: false,
  );
  expect(writeRes.loadStopFired, isTrue);
  expect(writeRes.inMemoryCookieWritten, isTrue);
  expect(writeRes.inMemoryStorageWritten, isTrue);

  // 3. Credential-only clear MUST remove credentials while preserving WebView.
  await CampusNativeLogin.clear();
  expect(await CampusNativeLogin.hasSaved(), isFalse);
  expect(await CampusNativeLogin.hasSavedForRecovery(), isFalse);
  expect(await _take('library', _casFor(_libraryService)), isNull);
  expect(await _take('classroom', _casFor(_classroomService)), isNull);

  final cmCookies = await CookieManager.instance().getCookies(
    url: WebUri('$_syntheticOrigin/'),
  );
  final cmHasSep = cmCookies.any(
    (c) => c.name == sepCookie && c.value?.toString() == sepVal,
  );
  final probe = await _probeSyntheticWebView(
    tester,
    cookieNames: [sepCookie],
    storageKeys: [sepLs],
  );
  expect(cmHasSep, isTrue);
  expect(probe.cookies[sepCookie], sepVal);
  expect(probe.storage[sepLs], sepVal);

  assertions['credentialsClearedOnly'] = true;
  assertions['webViewCookiePreservedImmediate'] = true;
  assertions['webViewStoragePreservedImmediate'] = true;
}

Future<void> _runVerifyCredClearAndLogout(
  WidgetTester tester,
  _StageRequest request,
  Map<String, Object?> assertions,
) async {
  // 1. Cross-process verification after credential-only clear.
  expect(await CampusNativeLogin.hasSaved(), isFalse);
  expect(await CampusNativeLogin.hasSavedForRecovery(), isFalse);
  expect(await _take('library', _casFor(_libraryService)), isNull);
  expect(await _take('classroom', _casFor(_classroomService)), isNull);

  final sepCookie = _normalCookieName('sep');
  final sepLs = _normalStorageKey('sep');
  final sepVal = _markerValue(request.markerNonce, 'normal', 'sep');

  final cmBefore = await CookieManager.instance().getCookies(
    url: WebUri('$_syntheticOrigin/'),
  );
  final cmHasSep = cmBefore.any(
    (c) => c.name == sepCookie && c.value?.toString() == sepVal,
  );
  final probeBefore = await _probeSyntheticWebView(
    tester,
    cookieNames: [sepCookie],
    storageKeys: [sepLs],
  );
  expect(cmHasSep, isTrue);
  expect(probeBefore.cookies[sepCookie], sepVal);
  expect(probeBefore.storage[sepLs], sepVal);
  assertions['credClearPersistedCrossProcess'] = true;
  assertions['webViewCookiePreservedCrossProcess'] = true;
  assertions['webViewStoragePreservedCrossProcess'] = true;

  // 2. Save a synthetic offline schedule (only when no schedule file exists)
  //    so logout proves offline schedule content remains loadable and usable.
  final scheduleFile = await applicationFile(StoragePolicy.scheduleFile);
  if (await scheduleFile.exists()) {
    throw StateError(
      'Refusing to overwrite pre-existing schedule file during P4.1 logout test.',
    );
  }
  final scheduleRepo = FileScheduleRepository();
  final syntheticSchedule = _buildSyntheticSchedule(request.markerNonce);
  await scheduleRepo.save(syntheticSchedule);
  _assertSyntheticScheduleUsable(
    await scheduleRepo.load(),
    request.markerNonce,
  );
  assertions['syntheticScheduleSavedBeforeLogout'] = true;

  // 3. Save synthetic credentials again so logout proves BOTH credentials and
  //    WebView cookies + WebStorage are cleared together while schedule stays.
  final logoutCreds = _syntheticCredentials(
    request.markerNonce,
    request.credVersion,
  );
  expect(await CampusNativeLogin.save(logoutCreds), isTrue);
  expect(await CampusNativeLogin.hasSaved(), isTrue);
  expect(await CampusNativeLogin.hasSavedForRecovery(), isTrue);

  // Ensure no WebView widget is mounted when clearSession runs WebStorage clear.
  await tester.pumpWidget(const SizedBox.shrink());
  await CampusNativeLogin.clearWithSession();
  // Allow Chromium's asynchronous WebStorage.deleteAllData() to flush.
  await Future<void>.delayed(const Duration(milliseconds: 400));

  expect(await CampusNativeLogin.hasSaved(), isFalse);
  expect(await CampusNativeLogin.hasSavedForRecovery(), isFalse);
  expect(await _take('library', _casFor(_libraryService)), isNull);
  expect(await _take('classroom', _casFor(_classroomService)), isNull);

  final cmAfter = await CookieManager.instance().getCookies(
    url: WebUri('$_syntheticOrigin/'),
  );
  final remainingCmP41 = cmAfter
      .where((c) => c.name.startsWith('p4_1_'))
      .length;
  final probeAfter = await _probeSyntheticWebView(
    tester,
    cookieNames: [sepCookie],
    storageKeys: [sepLs],
  );
  expect(remainingCmP41, 0);
  expect(probeAfter.p41CookieCount, 0);
  expect(probeAfter.p41StorageCount, 0);
  _assertSyntheticScheduleUsable(
    await scheduleRepo.load(),
    request.markerNonce,
  );

  assertions['logoutClearedCredentialsImmediate'] = true;
  assertions['logoutClearedCookiesImmediate'] = remainingCmP41 == 0;
  assertions['logoutClearedStorageImmediate'] = probeAfter.p41StorageCount == 0;
  assertions['scheduleUsableAfterLogoutImmediate'] = true;
}

Future<void> _runVerifyAfterLogout(
  WidgetTester tester,
  _StageRequest request,
  Directory harnessDir,
  Map<String, Object?> assertions,
) async {
  expect(await CampusNativeLogin.hasSaved(), isFalse);
  expect(await CampusNativeLogin.hasSavedForRecovery(), isFalse);
  expect(await _take('library', _casFor(_libraryService)), isNull);
  expect(await _take('classroom', _casFor(_classroomService)), isNull);

  final cmAfter = await CookieManager.instance().getCookies(
    url: WebUri('$_syntheticOrigin/'),
  );
  final remainingCmP41 = cmAfter
      .where((c) => c.name.startsWith('p4_1_'))
      .length;
  final probe = await _probeSyntheticWebView(
    tester,
    cookieNames: const [],
    storageKeys: const [],
  );
  expect(remainingCmP41, 0);
  expect(probe.p41CookieCount, 0);
  expect(probe.p41StorageCount, 0);

  // Cold-start reload via FileScheduleRepository.load() to prove the offline
  // schedule survived logout and decodes into usable courses and occurrences.
  final scheduleRepo = FileScheduleRepository();
  final reloaded = await scheduleRepo.load();
  _assertSyntheticScheduleUsable(reloaded, request.markerNonce);

  // Clean up only our verified synthetic schedule file so reruns on the same
  // empty emulator pass preflight without needing pm clear.
  final scheduleFile = await applicationFile(StoragePolicy.scheduleFile);
  if (reloaded.courses.length == 1 &&
      reloaded.courses.single.id == _syntheticCourseId(request.markerNonce) &&
      await scheduleFile.exists()) {
    await scheduleFile.delete();
  }

  await _deletePrivateReservation(harnessDir);
  assertions['logoutCredentialsClearedCrossProcess'] = true;
  assertions['logoutCookiesClearedCrossProcess'] = true;
  assertions['logoutStorageClearedCrossProcess'] = true;
  assertions['scheduleReloadedAfterLogoutColdStart'] = true;
  assertions['scheduleContentAndOccurrencesUsable'] = true;
  assertions['syntheticScheduleCleanedUpAfterVerify'] = true;
}

const _syntheticSemester = '2026-2027-1';
final _syntheticTermStart = DateTime(2026, 9, 7);

String _syntheticCourseId(String nonce) => 'p41-syn-course-$nonce';
String _syntheticCourseName(String nonce) => '合成持久化验证课-$nonce';
String _syntheticScheduleSummary(String nonce) =>
    'p41-synthetic-schedule-$nonce';

ScheduleData _buildSyntheticSchedule(String nonce) {
  final importedAt = DateTime.utc(2026, 12, 29, 5, 0);
  final summary = _syntheticScheduleSummary(nonce);
  return ScheduleData(
    courses: [
      Course(
        id: _syntheticCourseId(nonce),
        name: _syntheticCourseName(nonce),
        teacher: '合成教师',
        place: '合成教室101',
        day: 1,
        weeks: '1-16',
        periods: const [1, 2],
        segments: const [TeachingSegment('08:30', '10:15')],
        semester: _syntheticSemester,
        termStart: _syntheticTermStart,
        dataSource: 'synthetic-p4-1',
      ),
    ],
    importedAt: importedAt,
    summary: summary,
    importedAtBySemester: {_syntheticSemester: importedAt},
    summaryBySemester: {_syntheticSemester: summary},
  );
}

void _assertSyntheticScheduleUsable(ScheduleData data, String nonce) {
  expect(data.isDemo, isFalse);
  expect(data.semesters, const [_syntheticSemester]);
  expect(data.courses.length, 1);
  final course = data.courses.single;
  expect(course.id, _syntheticCourseId(nonce));
  expect(course.name, _syntheticCourseName(nonce));
  expect(course.teacher, '合成教师');
  expect(course.place, '合成教室101');
  expect(course.day, 1);
  expect(course.weeks, '1-16');
  expect(course.periods, const [1, 2]);
  expect(course.segments.length, 1);
  expect(course.segments.single.start, '08:30');
  expect(course.segments.single.end, '10:15');
  expect(isoDate(course.termStart), '2026-09-07');
  expect(data.summaryFor(_syntheticSemester), _syntheticScheduleSummary(nonce));
  final dayEvents = occurrencesOn(data.courses, _syntheticTermStart);
  expect(dayEvents.length, 1);
  expect(dayEvents.single.course.id, course.id);
  expect(dayEvents.single.start, DateTime(2026, 9, 7, 8, 30));
  expect(dayEvents.single.end, DateTime(2026, 9, 7, 10, 15));
}

class _WebViewWriteResult {
  const _WebViewWriteResult({
    required this.commitVisibleFired,
    required this.loadStopFired,
    required this.inMemoryCookieWritten,
    required this.inMemoryStorageWritten,
  });

  final bool commitVisibleFired;
  final bool loadStopFired;
  final bool inMemoryCookieWritten;
  final bool inMemoryStorageWritten;
}

Future<_WebViewWriteResult> _writeSyntheticWebViewMarker(
  WidgetTester tester, {
  required String path,
  required String cookieName,
  required String storageKey,
  required String value,
  required bool earlyExitBeforeLoadStop,
}) async {
  final pageUrl = '$_syntheticOrigin$path';
  final holdImageUrl = '$_syntheticOrigin/early-hold-$cookieName.png';
  final holdCompleter = Completer<void>();
  final readyCompleter = Completer<InAppWebViewController>();
  var commitVisibleFired = false;
  var loadStopFired = false;

  final html =
      '''
<!doctype html>
<html>
<head>
  <meta charset="utf-8">
  <title>P4.1 Synthetic</title>
  <script>
    document.cookie = ${jsonEncode('$cookieName=$value; Path=/; Max-Age=86400; Secure; SameSite=Lax')};
    window.localStorage.setItem(${jsonEncode(storageKey)}, ${jsonEncode(value)});
    window.__p41Written = true;
  </script>
</head>
<body>
  <p>P4.1 synthetic offline probe</p>
  ${earlyExitBeforeLoadStop ? '<img src="$holdImageUrl" width="16" height="16" alt="hold">' : ''}
</body>
</html>
''';

  final settings = restrictedWebViewSettings(cacheEnabled: false)
    ..useShouldInterceptRequest = true;

  var inMemoryCookieWritten = false;
  var inMemoryStorageWritten = false;

  try {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            height: 240,
            child: InAppWebView(
              key: ValueKey('p41-write-$path'),
              initialUrlRequest: URLRequest(url: WebUri(pageUrl)),
              initialSettings: settings,
              shouldOverrideUrlLoading: (_, action) async {
                final uri = action.request.url;
                final allowed =
                    uri != null &&
                    uri.scheme == 'https' &&
                    uri.host == _syntheticHost;
                return allowed
                    ? NavigationActionPolicy.ALLOW
                    : NavigationActionPolicy.CANCEL;
              },
              onCreateWindow: (_, _) async => false,
              onReceivedServerTrustAuthRequest: cancelWebViewServerTrust,
              onPermissionRequest: denyWebViewPermission,
              shouldInterceptRequest: (_, request) async {
                final url = request.url.toString();
                if (url == pageUrl) {
                  return _syntheticResponse('text/html', html);
                }
                if (earlyExitBeforeLoadStop && url == holdImageUrl) {
                  // Hold subresource so onPageCommitVisible fires while
                  // onPageFinished (CookieManager.flush) / onLoadStop stays pending.
                  await holdCompleter.future.timeout(
                    const Duration(seconds: 15),
                    onTimeout: () {},
                  );
                  return _syntheticResponse('text/plain', '', status: 404);
                }
                return _syntheticResponse('text/plain', '', status: 404);
              },
              onPageCommitVisible: (controller, _) {
                commitVisibleFired = true;
                if (earlyExitBeforeLoadStop && !readyCompleter.isCompleted) {
                  readyCompleter.complete(controller);
                }
              },
              onLoadStop: (controller, _) {
                loadStopFired = true;
                if (!earlyExitBeforeLoadStop && !readyCompleter.isCompleted) {
                  readyCompleter.complete(controller);
                }
              },
            ),
          ),
        ),
      ),
    );

    final controller = await readyCompleter.future.timeout(
      const Duration(seconds: 15),
    );
    // Verify in-memory writes; for early-exit this runs before onLoadStop.
    for (var attempt = 0; attempt < 20; attempt++) {
      final raw = await controller.evaluateJavascript(
        source:
            '''
(() => JSON.stringify({
  written: window.__p41Written === true,
  cookie: document.cookie || '',
  storage: window.localStorage.getItem(${jsonEncode(storageKey)})
}))()
''',
      );
      final map = _decodeJsMap(raw);
      final cookieStr = map['cookie']?.toString() ?? '';
      inMemoryCookieWritten = _parseCookieMap(cookieStr)[cookieName] == value;
      inMemoryStorageWritten = map['storage']?.toString() == value;
      if (map['written'] == true &&
          inMemoryCookieWritten &&
          inMemoryStorageWritten) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    if (earlyExitBeforeLoadStop) {
      // Unmount WebView immediately BEFORE releasing holdCompleter, mirroring
      // CampusLoginPage popping on onPageCommitVisible prior to onLoadStop.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    if (!holdCompleter.isCompleted) {
      holdCompleter.complete();
    }
  }

  return _WebViewWriteResult(
    commitVisibleFired: commitVisibleFired,
    loadStopFired: loadStopFired,
    inMemoryCookieWritten: inMemoryCookieWritten,
    inMemoryStorageWritten: inMemoryStorageWritten,
  );
}

class _WebViewProbeResult {
  const _WebViewProbeResult({
    required this.cookies,
    required this.storage,
    required this.p41CookieCount,
    required this.p41StorageCount,
  });

  final Map<String, String> cookies;
  final Map<String, String?> storage;
  final int p41CookieCount;
  final int p41StorageCount;
}

Future<_WebViewProbeResult> _probeSyntheticWebView(
  WidgetTester tester, {
  required List<String> cookieNames,
  required List<String> storageKeys,
}) async {
  const probeUrl = '$_syntheticOrigin/probe';
  final loaded = Completer<InAppWebViewController>();
  final settings = restrictedWebViewSettings(cacheEnabled: false)
    ..useShouldInterceptRequest = true;

  try {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            height: 240,
            child: InAppWebView(
              key: ValueKey(
                'p41-probe-${DateTime.now().microsecondsSinceEpoch}',
              ),
              initialUrlRequest: URLRequest(url: WebUri(probeUrl)),
              initialSettings: settings,
              shouldOverrideUrlLoading: (_, action) async {
                final uri = action.request.url;
                final allowed =
                    uri != null &&
                    uri.scheme == 'https' &&
                    uri.host == _syntheticHost;
                return allowed
                    ? NavigationActionPolicy.ALLOW
                    : NavigationActionPolicy.CANCEL;
              },
              onCreateWindow: (_, _) async => false,
              onReceivedServerTrustAuthRequest: cancelWebViewServerTrust,
              onPermissionRequest: denyWebViewPermission,
              shouldInterceptRequest: (_, request) async {
                if (request.url.toString() == probeUrl) {
                  return _syntheticResponse(
                    'text/html',
                    '<!doctype html><html><head><meta charset="utf-8">'
                        '<title>P4.1 Probe</title></head>'
                        '<body><p>P4.1 synthetic read-only probe</p></body></html>',
                  );
                }
                return _syntheticResponse('text/plain', '', status: 404);
              },
              onLoadStop: (controller, _) {
                if (!loaded.isCompleted) {
                  loaded.complete(controller);
                }
              },
            ),
          ),
        ),
      ),
    );

    final controller = await loaded.future.timeout(const Duration(seconds: 15));
    final raw = await controller.evaluateJavascript(
      source:
          '''
(() => {
  const keys = ${jsonEncode(storageKeys)};
  const storage = {};
  for (const key of keys) {
    storage[key] = window.localStorage.getItem(key);
  }
  let p41StorageCount = 0;
  for (let i = 0; i < window.localStorage.length; i++) {
    const k = window.localStorage.key(i);
    if (k && k.startsWith('p4_1_')) p41StorageCount++;
  }
  return JSON.stringify({
    cookie: document.cookie || '',
    storage,
    p41StorageCount
  });
})()
''',
    );
    final map = _decodeJsMap(raw);
    final parsedCookies = _parseCookieMap(map['cookie']?.toString() ?? '');
    final p41CookieCount = parsedCookies.keys
        .where((name) => name.startsWith('p4_1_'))
        .length;
    final selectedCookies = <String, String>{
      for (final name in cookieNames)
        if (parsedCookies.containsKey(name)) name: parsedCookies[name]!,
    };
    final rawStorage = map['storage'];
    final selectedStorage = <String, String?>{
      for (final key in storageKeys)
        key: rawStorage is Map ? rawStorage[key]?.toString() : null,
    };
    final rawStorageCount = map['p41StorageCount'];
    final p41StorageCount = rawStorageCount is num
        ? rawStorageCount.toInt()
        : 0;

    return _WebViewProbeResult(
      cookies: selectedCookies,
      storage: selectedStorage,
      p41CookieCount: p41CookieCount,
      p41StorageCount: p41StorageCount,
    );
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }
}

WebResourceResponse _syntheticResponse(
  String contentType,
  String body, {
  int status = 200,
}) => WebResourceResponse(
  contentType: contentType,
  contentEncoding: 'utf-8',
  statusCode: status,
  reasonPhrase: status == 200 ? 'OK' : 'Not Found',
  headers: {'Content-Type': contentType, 'Cache-Control': 'no-store'},
  data: utf8.encode(body),
);

Map<String, dynamic> _decodeJsMap(Object? raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) {
    return raw.map((key, value) => MapEntry(key.toString(), value));
  }
  if (raw is String && raw.isNotEmpty) {
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) {
      return decoded.map((key, value) => MapEntry(key.toString(), value));
    }
  }
  return const {};
}

Map<String, String> _parseCookieMap(String rawCookie) {
  final result = <String, String>{};
  for (final pair in rawCookie.split(';')) {
    final trimmed = pair.trim();
    if (trimmed.isEmpty) continue;
    final eq = trimmed.indexOf('=');
    if (eq <= 0) continue;
    result[trimmed.substring(0, eq).trim()] = trimmed.substring(eq + 1).trim();
  }
  return result;
}
