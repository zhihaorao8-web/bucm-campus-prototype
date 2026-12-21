/// One document only. No answer key, prior choices, score, URL or attempt ID.
final class BlackboardAttempt {
  BlackboardAttempt(List<AttemptItem> items) : items = List.unmodifiable(items);

  final List<AttemptItem> items;
  Iterable<AttemptSingleChoice> get playable =>
      items.whereType<AttemptSingleChoice>();
  bool get canPractice => playable.isNotEmpty;
}

sealed class AttemptItem {
  const AttemptItem();

  /// The displayed number, never inferred from the list position.
  int? get number;
}

final class AttemptSingleChoice extends AttemptItem {
  AttemptSingleChoice(this.number, this.stem, List<String> options)
    : options = List.unmodifiable(options);

  @override
  final int number;
  final String stem;
  final List<String> options;
}

enum AttemptSkip { numbering, incomplete, ambiguous, media, unsupported }

/// Discard partial content instead of retaining a misleading fragment.
final class AttemptSkipped extends AttemptItem {
  const AttemptSkipped(this.number, this.reason);

  @override
  final int? number;
  final AttemptSkip reason;
}
