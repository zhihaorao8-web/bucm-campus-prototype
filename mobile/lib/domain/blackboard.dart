/// Ephemeral data from one foreground read. Never serialize or log these objects.
sealed class BlackboardPage {}

enum BlackboardListKind { courses, graded, attempts, catalog }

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

final class BlackboardReview extends BlackboardPage {
  BlackboardReview(List<BlackboardQuestion> questions, {this.attempt})
    : questions = List.unmodifiable(questions);
  // In-memory scope only. Missing or ambiguous IDs disable school records.
  final String? attempt;
  final List<BlackboardQuestion> questions;
}

enum BlackboardQuestionType { unknown, singleChoice, multipleChoice }

sealed class BlackboardQuestion {
  const BlackboardQuestion(this.number);
  final int number;
}

/// Do not present partial text as a valid question.
final class OfficialOnly extends BlackboardQuestion {
  const OfficialOnly(super.number);
}

final class BlackboardStem extends BlackboardQuestion {
  const BlackboardStem(super.number, this.stem, this.score);
  final String stem;
  final String score;
}

final class BlackboardChoice extends BlackboardStem {
  BlackboardChoice(
    super.number,
    super.stem,
    super.score,
    this.type,
    List<String> options,
    Set<int> correct,
    Set<int>? selected,
  ) : options = List.unmodifiable(options),
      correct = Set.unmodifiable(correct),
      selected = selected == null ? null : Set.unmodifiable(selected);
  final BlackboardQuestionType type;
  final List<String> options;
  // Indices refer to the original displayed order, never shuffled labels.
  final Set<int> correct;
  // null means the original selection could not be uniquely identified.
  final Set<int>? selected;

  /// A fact about this submission only, separate from the school's type.
  bool get selectedMultiple => (selected?.length ?? 0) > 1;
}
