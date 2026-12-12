import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/network_policy.dart';
import '../domain/schedule.dart';
import '../platform/school_adapter.dart';
import '../platform/school_urls.dart';
import 'schedule_controller.dart';

typedef ImportTerm = (String, DateTime);

/// Only a saved start or a confirmed school calendar can skip the prompt.
ImportTerm? defaultImportTerm(ScheduleData saved, String semester) {
  if (semester.isEmpty) return null;
  final previous = saved.courses
      .where((c) => c.semester == semester)
      .firstOrNull;
  final monday =
      previous?.termStart ??
      (semester == '2026-2027-1' ? DateTime(2026, 9, 7) : null);
  return monday == null ? null : (semester, monday);
}

enum ScheduleImportStep { idle, navigating, waitingFile, reading }

/// The school page navigated while its address or script was being prepared.
final class ImportDocumentChanged implements Exception {
  const ImportDocumentChanged();
}

/// A probe never clicks or extracts. The script runs only after the coordinator
/// checks both the current operation and the school URL.
typedef ImportDocument = ({
  String address,
  bool authentication,
  Future<Map<String, dynamic>> Function() evaluate,
});

class ScheduleImportCoordinator extends ChangeNotifier {
  ScheduleImportCoordinator({
    required this.adapter,
    required this.schedule,
    required this.inspect,
    required this.setPopups,
    required this.authenticate,
    required this.chooseTable,
    required this.configureTerm,
    required this.onImported,
    required this.recoverUnreadable,
  });

  final SchoolAdapter adapter;
  final ScheduleController Function() schedule;
  final Future<ImportDocument> Function({required bool pageRead}) inspect;
  final Future<void> Function(bool enabled) setPopups;
  final Future<void> Function(String? address) authenticate;
  final Future<int?> Function(List<int> counts) chooseTable;
  final Future<ImportTerm?> Function(String detected) configureTerm;
  final void Function(String semester) onImported;
  final bool recoverUnreadable;

  Object _operation = Object();
  Object get operation => _operation;
  Timer? _timer;
  String _semester = '';
  bool _disposed = false;
  Completer<void>? _navigation;
  bool _manualExport = false;
  ScheduleImportStep _step = ScheduleImportStep.idle;
  bool get busy => _step == ScheduleImportStep.reading;
  bool get running => _step == ScheduleImportStep.navigating || waitingFile;
  bool get waitingFile => _step == ScheduleImportStep.waitingFile;
  String status = '请选择学校入口，打开学期理论课表后可自动导入。';

  void report(String text) {
    if (_disposed) return;
    status = text;
    notifyListeners();
  }

  Object _begin(ScheduleImportStep step) {
    _timer?.cancel();
    _timer = null;
    _navigation?.complete();
    _navigation = null;
    _manualExport = false;
    _semester = '';
    _step = step;
    return _operation = Object();
  }

  Future<void> cancel([String? message]) async {
    if (_disposed) return;
    _begin(ScheduleImportStep.idle);
    report(message ?? status);
    try {
      await setPopups(false);
    } catch (_) {
      // The WebView may already be gone. The operation is invalidated and
      // onCreateWindow still rejects unprompted windows while idle.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _begin(ScheduleImportStep.idle);
    super.dispose();
  }

  Future<void> start() async {
    if (_disposed || busy || running) return;
    final request = _begin(ScheduleImportStep.navigating);
    notifyListeners();
    try {
      await setPopups(true);
      if (request == _operation) await _poll(request, 0);
    } catch (_) {
      if (request == _operation) await cancel(_navigationFailure);
    }
  }

  static const _navigationFailure = '自动导航未完成。请进入学期理论课表后重试，或使用页面读取。';

  Future<void> _poll(Object request, int steps) async {
    if (request != _operation) return;
    if (steps >= ImportPolicy.maxNavigationSteps) {
      await cancel('自动导航已暂停。完成登录后，请重新点击自动导入。');
      return;
    }
    try {
      final document = await inspect(pageRead: false);
      if (request != _operation) return;
      if (document.authentication) {
        await _login(document.address);
        return;
      }
      if (!schoolUrl(document.address)) {
        report('请在学校官方认证页面完成登录，返回学校后继续。');
      } else {
        // Android may report the download before the click result. Wait for
        // the same script to confirm the export and supply its semester.
        _navigation = Completer<void>();
        final result = await document.evaluate();
        if (request != _operation) return;
        _navigation!.complete();
        _navigation = null;
        switch (result['state']) {
          case 'exportClicked':
            _semester = result['semester'] as String? ?? '';
            _step = ScheduleImportStep.waitingFile;
            _timer = Timer(ImportPolicy.exportWait, () {
              if (request == _operation) {
                unawaited(cancel('尚未收到导出文件。请检查页面，或手动点击学校的导出按钮。'));
              }
            });
            report('已触发学校官方导出，正在等待文件。');
            return;
          case 'blocked':
          case 'ambiguous':
          case 'filterMissing':
            await cancel('无法唯一确认全部周次或导出入口。请手动打开学期理论课表，选择全部周次后重试。');
            return;
          case 'login':
            await _login(null);
            return;
          default:
            report('正在打开学期理论课表并选择全部周次。');
        }
      }
    } on ImportDocumentChanged {
      if (request != _operation) return;
      _navigation?.complete();
      _navigation = null;
      // A normal redirect is another poll, never permission to export.
    } catch (_) {
      if (request == _operation) await cancel(_navigationFailure);
      return;
    }
    if (request != _operation) return;
    _timer = Timer(
      ImportPolicy.navigationPoll,
      () => _poll(request, steps + 1),
    );
  }

  Future<void> _login(String? address) async {
    final stopped = cancel();
    final request = _operation;
    await stopped;
    if (request == _operation) await authenticate(address);
  }

  /// A fresh interaction with the visible school page may start a manual export.
  void manualExportGesture() {
    if (_disposed || busy || running) return;
    _timer?.cancel();
    _manualExport = true;
    _timer = Timer(ImportPolicy.exportWait, () => _manualExport = false);
  }

  Future<void> download(String url, String userAgent) async {
    final navigation = _navigation;
    if (navigation != null) {
      final pending = _operation;
      await navigation.future;
      if (pending != _operation) return;
    }
    if (_disposed || busy || (!waitingFile && !_manualExport)) return;
    if (!schoolUrl(url)) {
      report('已阻止非学校 HTTPS 地址的导出。');
      return;
    }
    final semester = _semester;
    final request = _begin(ScheduleImportStep.reading);
    report('正在本机读取并校验官方 Excel，原有课表暂不改动。');
    try {
      await setPopups(false);
      if (request != _operation) return;
      final batch = await adapter.download(url, userAgent, semester);
      if (request == _operation) await _finish(request, batch, '官方 Excel');
    } catch (_) {
      if (request == _operation) report('官方 Excel 未能完整读取。请确认已登录并重新导出；旧课表未改动。');
    } finally {
      _endRead(request);
    }
  }

  Future<void> extract() async {
    if (_disposed || busy) return;
    final request = _begin(ScheduleImportStep.reading);
    report('正在读取当前课表页面。');
    try {
      await setPopups(false);
      if (request != _operation) return;
      final document = await inspect(pageRead: true);
      if (request != _operation) return;
      if (document.authentication) {
        await _login(document.address);
        return;
      }
      if (!schoolUrl(document.address)) throw const FormatException();
      final result = await document.evaluate();
      if (request != _operation) return;
      if (result['full'] != true) {
        report(
          result['refreshing'] == true
              ? '学校课表仍在刷新。请等页面更新后重试，旧课表未改动。'
              : '页面读取暂未确认“学期理论课表 / 全部周次”。请先选择全部周次，避免用一周课表覆盖整学期。',
        );
        return;
      }
      final tables = (result['tables'] as List).cast<Map>();
      if (tables.isEmpty) throw const FormatException();
      final index = tables.length == 1
          ? 0
          : await chooseTable([
              for (final table in tables) (table['candidates'] as List).length,
            ]);
      if (request != _operation) return;
      if (index == null) {
        report('已取消页面读取。');
        return;
      }
      final batch = await adapter.parseDom(
        Map<String, dynamic>.from(tables[index]),
        result['semester'] as String? ?? '',
      );
      if (request != _operation) return;
      batch.payload['hasUnscheduled'] = result['hasUnscheduled'] == true;
      await _finish(request, batch, '页面读取');
    } catch (_) {
      if (request == _operation) report('没有完整读取课表。请打开学期理论课表并选择全部周次后重试，旧课表未改动。');
    } finally {
      _endRead(request);
    }
  }

  void _endRead(Object request) {
    if (request != _operation) return;
    _begin(ScheduleImportStep.idle);
    notifyListeners();
  }

  Future<void> _finish(Object request, ParsedBatch batch, String source) async {
    final saved = schedule().importBaseline(
      recoverUnreadable: recoverUnreadable,
    );
    final config =
        defaultImportTerm(saved, batch.semester) ??
        await configureTerm(batch.semester);
    if (request != _operation) return;
    if (config == null) {
      report('已取消导入，旧课表未改动。');
      return;
    }
    final (term, monday) = config;
    final courses = await adapter.validate(batch, term, monday);
    if (request != _operation) return;
    final duplicate = batch.count - courses.length;
    final summary =
        '$source导入 ${courses.length} 条排课规则，${batch.count} 段来源，合并 $duplicate 项完全重复。\n学期 $term，第1周周一 ${isoDate(monday)}。'
        '${batch.hasUnscheduled ? '\n另有“无课表课程”区域，因无排课时间，未排入课表。' : ''}'
        '\n已通过本批结构与时间校验；完整学期准确性仍需单独核对。';
    await schedule().importBatch(
      courses,
      summary,
      recoverUnreadable: recoverUnreadable,
    );
    if (request == _operation) onImported(term);
  }
}
