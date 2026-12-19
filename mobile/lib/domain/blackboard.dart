/// Ephemeral data from one foreground read. Never serialize or log these objects.
sealed class BlackboardPage {}

enum BlackboardListKind { courses, graded, attempts }

final class BlackboardItem {
  const BlackboardItem(this.title, this.detail, this.destination);
  final String title;
  final String? detail;
  // Null means the row is informational only; use the official page.
  final Uri? destination;
}

final class BlackboardList extends BlackboardPage {
  BlackboardList(this.kind, List<BlackboardItem> rows)
    : items = List.unmodifiable(rows);
  final BlackboardListKind kind;
  final List<BlackboardItem> items;
}

enum BlackboardIssue {
  authentication,
  restricted,
  unsupported,
  timeout,
  gateway,
  network,
}

final class BlackboardFailure extends BlackboardPage {
  BlackboardFailure(this.issue);
  final BlackboardIssue issue;
}
