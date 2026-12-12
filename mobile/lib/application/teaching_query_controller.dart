import '../platform/campus_login_navigation.dart';
import '../platform/session_epoch_guard.dart';
import '../platform/teaching_query_session.dart';

/// Records and per-source outcomes always come from the same notification.
class TeachingQueryResult<T> {
  TeachingQueryResult._(TeachingQuerySession<T> session, this.term)
    : records = session.status == TeachingQueryStatus.results
          ? List<T>.unmodifiable(session.records)
          : const [],
      sourceStatuses = Map.unmodifiable(session.sourceStatuses);

  final String term;
  final List<T> records;
  final Map<Enum, TeachingQueryStatus> sourceStatuses;
}

/// One identity per operation, even for consecutive queries of the same term.
class _Request {
  _Request(this.target, this.term, this.id)
    : epoch = schoolSessionEpoch.capture();

  final Object? id;
  final CampusLoginTarget target;
  final String? term; // null prepares the connection. '' queries all terms.
  final int epoch;
}

/// Page-local binding. The session owns navigation and transport. Only a
/// matching notification may replace the selected filters and visible data.
class TeachingQueryController<T> {
  _Request? _request;
  bool _running = false;
  TeachingQueryStatus _status = TeachingQueryStatus.idle;
  CampusLoginTarget _target = CampusLoginTarget.teaching;
  List<String> _terms = const [];
  String? _selectedTerm;
  TeachingQueryResult<T>? _result;

  CampusLoginTarget get target => _target;
  List<String> get terms => _terms;
  String? get selectedTerm => _selectedTerm;
  TeachingQueryResult<T>? get result => _result;
  TeachingQueryStatus get status =>
      _running ? TeachingQueryStatus.loading : _status;
  bool get isLoading => status == TeachingQueryStatus.loading;
  bool get querying => isLoading && _request?.term != null;
  bool get connected => _request != null || _status != TeachingQueryStatus.idle;
  bool get canPickTerm =>
      !isLoading && status != TeachingQueryStatus.login && _terms.isNotEmpty;
  bool get canQuery =>
      canPickTerm && _selectedTerm != null && _terms.contains(_selectedTerm);

  /// Standalone factories can provide a preconfigured route or a prepared session.
  void initialize(TeachingQuerySession<T> session) {
    reset(resetTarget: true);
    if (session.target == CampusLoginTarget.vpn) _target = session.target;
    if (session.status == TeachingQueryStatus.idle) return;
    final hasResult =
        session.status == TeachingQueryStatus.results ||
        session.status == TeachingQueryStatus.empty;
    _request = _Request(
      _target,
      hasResult ? session.selectedTerm : null,
      session.requestId,
    );
    accept(session);
  }

  void reset({bool resetTarget = false}) {
    _request = null;
    _running = false;
    _result = null;
    _terms = const [];
    _selectedTerm = null;
    _status = TeachingQueryStatus.idle;
    if (resetTarget) _target = CampusLoginTarget.teaching;
  }

  Object beginConnect(CampusLoginTarget target) {
    reset();
    _target = target;
    return _begin(null);
  }

  Object? beginQuery() => canQuery ? _begin(_selectedTerm) : null;

  Object _begin(String? term) {
    _running = true;
    _result = null;
    _status = TeachingQueryStatus.loading;
    final id = Object();
    _request = _Request(_target, term, id);
    return id;
  }

  /// Selecting another term must not revive the previous result on switch-back.
  void selectTerm(String term) {
    if (!canPickTerm || term == _selectedTerm || !_terms.contains(term)) {
      return;
    }
    _selectedTerm = term;
    detachResult();
  }

  /// Keep the official navigation context, but stop accepting its old results.
  void detachResult() {
    final wasQuery = _request?.term != null;
    _request = null;
    _running = false;
    _result = null;
    if (_status == TeachingQueryStatus.loading ||
        (wasQuery && _status != TeachingQueryStatus.login)) {
      _status = _selectedTerm == null
          ? TeachingQueryStatus.idle
          : TeachingQueryStatus.ready;
    }
  }

  bool finish(Object request, TeachingQuerySession<T> session) {
    if (!identical(request, _request?.id)) return false;
    _running = false;
    if (_status == TeachingQueryStatus.loading) accept(session);
    return true;
  }

  void accept(TeachingQuerySession<T> session) {
    final request = _request;
    if (request == null ||
        !identical(session.requestId, request.id) ||
        session.target != request.target ||
        !schoolSessionEpoch.isCurrent(request.epoch)) {
      return;
    }
    final status = session.status;
    final term = request.term;
    final terms = session.terms;
    final reported = session.selectedTerm;
    final matchesTerm =
        term != null && term == reported && terms.contains(term);
    // A timeout drops the document and its filters. It can report failure
    // without a term, but cannot supply rows or per-source results.
    if (!matchesTerm &&
        (status == TeachingQueryStatus.results ||
            status == TeachingQueryStatus.empty ||
            (term != null && (reported != null || terms.isNotEmpty)))) {
      return;
    }

    _status = status;
    _terms = List.unmodifiable(terms);
    _selectedTerm = terms.contains(reported) ? reported : terms.firstOrNull;
    _result =
        matchesTerm &&
            status != TeachingQueryStatus.loading &&
            status != TeachingQueryStatus.idle &&
            status != TeachingQueryStatus.ready
        ? TeachingQueryResult._(session, term)
        : null;
  }
}
