import 'dart:convert';

import 'errors.dart';

Map<String, Object?> _jsonMap(Object? value) =>
    (value as Map).cast<String, Object?>();

String _string(Object? value) => value as String;
int _int(Object? value) => (value as num).toInt();
double _double(Object? value) => (value as num).toDouble();
bool _bool(Object? value) => value as bool;

enum CardKind {
  basic('basic'),
  reversed('reversed'),
  typein('typein'),
  cloze('cloze');

  const CardKind(this.wireName);
  final String wireName;

  static CardKind parse(String value) => values.firstWhere(
    (kind) => kind.wireName == value,
    orElse: () => throw const ValidationException(
      'UNKNOWN_CARD_KIND',
      'Unknown card type.',
    ),
  );
}

enum Rating {
  again(1),
  hard(2),
  good(3),
  easy(4);

  const Rating(this.value);
  final int value;

  static Rating parse(int value) => values.firstWhere(
    (rating) => rating.value == value,
    orElse: () => throw const ValidationException(
      'INVALID_RATING',
      'Rating must be between 1 and 4.',
    ),
  );
}

final class DeckFolderInput {
  const DeckFolderInput({required this.name, this.icon = '', this.parentId});

  final String name;
  final String icon;

  /// Where a new folder goes; moving an existing one is `moveFolder`.
  final String? parentId;

  DeckFolderInput normalized() {
    if (name.trim().isEmpty) {
      throw const ValidationException(
        'EMPTY_FOLDER_NAME',
        'Please enter a folder name.',
      );
    }
    return DeckFolderInput(name: name.trim(), icon: icon, parentId: parentId);
  }
}

final class DeckFolder {
  const DeckFolder({
    required this.id,
    required this.name,
    required this.icon,
    required this.position,
    required this.createdAt,
    required this.updatedAt,
    this.parentId,
  });

  final String id;
  final String name;
  final String icon;
  final int position;
  final int createdAt;
  final int updatedAt;

  /// The folder this one is nested in; null at the top level.
  final String? parentId;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    'parentId': parentId,
    'position': position,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };

  factory DeckFolder.fromJson(Object? json) {
    final map = _jsonMap(json);
    return DeckFolder(
      id: _string(map['id']),
      name: _string(map['name']),
      icon: _string(map['icon'] ?? ''),
      position: _int(map['position']),
      createdAt: _int(map['createdAt']),
      updatedAt: _int(map['updatedAt']),
      parentId: map['parentId'] as String?,
    );
  }
}

final class DeckInput {
  const DeckInput({
    required this.name,
    this.description = '',
    this.favorite = false,
    this.newCardsPerDay = 20,
    this.folderId,
    this.icon = '',
  });

  final String name;
  final String description;
  final bool favorite;
  final int newCardsPerDay;
  final String? folderId;
  final String icon;

  DeckInput normalized() {
    if (name.trim().isEmpty) {
      throw const ValidationException(
        'EMPTY_DECK_NAME',
        'Please enter a deck name.',
      );
    }
    return DeckInput(
      name: name.trim(),
      description: description.trim(),
      favorite: favorite,
      newCardsPerDay: newCardsPerDay.clamp(0, 9999),
      folderId: folderId,
      icon: icon,
    );
  }
}

final class Deck {
  const Deck({
    required this.id,
    required this.name,
    required this.description,
    required this.favorite,
    required this.newCardsPerDay,
    required this.createdAt,
    required this.updatedAt,
    this.newCount = 0,
    this.learningCount = 0,
    this.dueCount = 0,
    this.totalCount = 0,
    this.folderId,
    this.icon = '',
    this.position = 0,
  });

  final String id;
  final String name;
  final String description;
  final bool favorite;
  final int newCardsPerDay;
  final int createdAt;
  final int updatedAt;
  final int newCount;
  final int learningCount;
  final int dueCount;
  final int totalCount;
  final String? folderId;
  final String icon;
  final int position;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'favorite': favorite,
    'newCardsPerDay': newCardsPerDay,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'folderId': folderId,
    'icon': icon,
    'position': position,
  };

  factory Deck.fromJson(Object? json) {
    final map = _jsonMap(json);
    return Deck(
      id: _string(map['id']),
      name: _string(map['name']),
      description: _string(map['description'] ?? ''),
      favorite: _bool(map['favorite']),
      newCardsPerDay: _int(map['newCardsPerDay']),
      createdAt: _int(map['createdAt']),
      updatedAt: _int(map['updatedAt']),
      folderId: map['folderId'] as String?,
      icon: _string(map['icon'] ?? ''),
      position: _int(map['position']),
    );
  }
}

List<int> clozeIndices(String front) {
  final indices =
      RegExp(r'\{\{c(\d+)::')
          .allMatches(front)
          .map((match) => int.tryParse(match.group(1)!))
          .whereType<int>()
          .toSet()
          .toList()
        ..sort();
  return indices;
}

String renderCloze(String content, int activeIndex, bool revealed) {
  if (activeIndex == 0) return content;
  return content.replaceAllMapped(
    RegExp(r'\{\{c(\d+)::(.*?)(?:::(.*?))?\}\}'),
    (match) {
      if (int.parse(match.group(1)!) != activeIndex) return match.group(2)!;
      if (revealed) return '**${match.group(2)}**';
      return '**[${match.group(3) ?? '…'}]**';
    },
  );
}

final class NoteInput {
  const NoteInput({
    required this.deckId,
    required this.kind,
    required this.front,
    this.back = '',
    this.tags = '',
    this.hint = '',
    this.caseSensitive = true,
    this.ignoreWhitespace = true,
  });

  final String deckId;
  final CardKind kind;
  final String front;
  final String back;
  final String tags;
  final String hint;

  /// Type-in answers only: whether letter case must match.
  final bool caseSensitive;

  /// Type-in answers only: whether surrounding and repeated spaces are ignored.
  final bool ignoreWhitespace;

  NoteInput normalized() {
    if (front.trim().isEmpty) {
      throw const ValidationException(
        'EMPTY_FRONT',
        'The front side cannot be empty.',
      );
    }
    if (kind == CardKind.cloze && clozeIndices(front).isEmpty) {
      throw const ValidationException(
        'CLOZE_REQUIRED',
        'Cloze cards need at least one gap such as {{c1::answer}}.',
      );
    }
    if (kind == CardKind.typein && back.trim().isEmpty) {
      throw const ValidationException(
        'ANSWER_REQUIRED',
        'Type-in cards need the expected answer on the back.',
      );
    }
    return NoteInput(
      deckId: deckId,
      kind: kind,
      front: front.trim(),
      back: back.trim(),
      tags: tags.trim(),
      hint: hint.trim(),
      caseSensitive: caseSensitive,
      ignoreWhitespace: ignoreWhitespace,
    );
  }
}

/// The card indices a note produces, matching the desktop: one card for basic
/// and type-in notes, front-to-back (0) and back-to-front (-1) for reversed
/// notes, and one card per gap number for cloze notes.
List<int> cardIndices(CardKind kind, String front) => switch (kind) {
  CardKind.basic || CardKind.typein => const [0],
  CardKind.reversed => const [0, -1],
  CardKind.cloze => clozeIndices(front),
};

final class NoteView {
  const NoteView({
    required this.id,
    required this.deckId,
    required this.deckName,
    required this.kind,
    required this.front,
    required this.back,
    required this.tags,
    required this.createdAt,
    required this.updatedAt,
    this.cardCount = 0,
    this.dueCount = 0,
    this.hint = '',
    this.caseSensitive = true,
    this.ignoreWhitespace = true,
  });

  final String id;
  final String deckId;
  final String deckName;
  final CardKind kind;
  final String front;
  final String back;
  final String tags;
  final int createdAt;
  final int updatedAt;
  final int cardCount;
  final int dueCount;
  final String hint;
  final bool caseSensitive;
  final bool ignoreWhitespace;

  /// The desktop's `answer_config` column format.
  String get answerConfig => jsonEncode({
    'case_sensitive': caseSensitive,
    'ignore_whitespace': ignoreWhitespace,
  });

  Map<String, Object?> toJson() => {
    'id': id,
    'deckId': deckId,
    'kind': kind.wireName,
    'front': front,
    'back': back,
    'tags': tags,
    'hint': hint,
    'caseSensitive': caseSensitive,
    'ignoreWhitespace': ignoreWhitespace,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };

  factory NoteView.fromJson(Object? json) {
    final map = _jsonMap(json);
    return NoteView(
      id: _string(map['id']),
      deckId: _string(map['deckId']),
      deckName: _string(map['deckName'] ?? ''),
      kind: CardKind.parse(_string(map['kind'])),
      front: _string(map['front']),
      back: _string(map['back'] ?? ''),
      tags: _string(map['tags'] ?? ''),
      createdAt: _int(map['createdAt']),
      updatedAt: _int(map['updatedAt']),
      hint: _string(map['hint'] ?? ''),
      caseSensitive: map['caseSensitive'] as bool? ?? true,
      ignoreWhitespace: map['ignoreWhitespace'] as bool? ?? true,
    );
  }
}

final class SchedulingState {
  const SchedulingState({
    required this.due,
    required this.stability,
    required this.stabilityFast,
    required this.difficulty,
    required this.elapsedDays,
    required this.scheduledDays,
    required this.learningSteps,
    required this.reps,
    required this.lapses,
    required this.state,
    required this.lastReview,
  });

  factory SchedulingState.initial(int timestamp) => SchedulingState(
    due: timestamp,
    stability: 0,
    stabilityFast: 0,
    difficulty: 0,
    elapsedDays: 0,
    scheduledDays: 0,
    learningSteps: 0,
    reps: 0,
    lapses: 0,
    state: 0,
    lastReview: null,
  );

  final int due;
  final double stability;
  final double stabilityFast;
  final double difficulty;
  final double elapsedDays;
  final double scheduledDays;
  final int learningSteps;
  final int reps;
  final int lapses;
  final int state;
  final int? lastReview;

  SchedulingState copyWith({
    int? due,
    double? stability,
    double? stabilityFast,
    double? difficulty,
    double? elapsedDays,
    double? scheduledDays,
    int? learningSteps,
    int? reps,
    int? lapses,
    int? state,
    int? lastReview,
    bool clearLastReview = false,
  }) => SchedulingState(
    due: due ?? this.due,
    stability: stability ?? this.stability,
    stabilityFast: stabilityFast ?? this.stabilityFast,
    difficulty: difficulty ?? this.difficulty,
    elapsedDays: elapsedDays ?? this.elapsedDays,
    scheduledDays: scheduledDays ?? this.scheduledDays,
    learningSteps: learningSteps ?? this.learningSteps,
    reps: reps ?? this.reps,
    lapses: lapses ?? this.lapses,
    state: state ?? this.state,
    lastReview: clearLastReview ? null : lastReview ?? this.lastReview,
  );

  Map<String, Object?> toJson() => {
    'due': due,
    'stability': stability,
    'stabilityFast': stabilityFast,
    'difficulty': difficulty,
    'elapsedDays': elapsedDays,
    'scheduledDays': scheduledDays,
    'learningSteps': learningSteps,
    'reps': reps,
    'lapses': lapses,
    'state': state,
    'lastReview': lastReview,
  };

  factory SchedulingState.fromJson(Object? json) {
    final map = _jsonMap(json);
    return SchedulingState(
      due: _int(map['due']),
      stability: _double(map['stability']),
      stabilityFast: _double(map['stabilityFast']),
      difficulty: _double(map['difficulty']),
      elapsedDays: _double(map['elapsedDays']),
      scheduledDays: _double(map['scheduledDays']),
      learningSteps: _int(map['learningSteps']),
      reps: _int(map['reps']),
      lapses: _int(map['lapses']),
      state: _int(map['state']),
      lastReview: map['lastReview'] == null ? null : _int(map['lastReview']),
    );
  }
}

final class CardView {
  const CardView({
    required this.id,
    required this.noteId,
    required this.deckId,
    required this.deckName,
    required this.kind,
    required this.front,
    required this.back,
    required this.tags,
    required this.clozeIndex,
    required this.scheduling,
    this.hint = '',
    this.caseSensitive = true,
    this.ignoreWhitespace = true,
  });

  final String id;
  final String noteId;
  final String deckId;
  final String deckName;
  final CardKind kind;
  final String front;
  final String back;
  final String tags;
  final int clozeIndex;
  final SchedulingState scheduling;
  final String hint;

  /// How a typed answer is compared; only meaningful for [CardKind.typein].
  final bool caseSensitive;
  final bool ignoreWhitespace;

  CardView copyWith({SchedulingState? scheduling}) => CardView(
    id: id,
    noteId: noteId,
    deckId: deckId,
    deckName: deckName,
    kind: kind,
    front: front,
    back: back,
    tags: tags,
    clozeIndex: clozeIndex,
    scheduling: scheduling ?? this.scheduling,
    hint: hint,
    caseSensitive: caseSensitive,
    ignoreWhitespace: ignoreWhitespace,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'noteId': noteId,
    'deckId': deckId,
    'clozeIndex': clozeIndex,
    ...scheduling.toJson(),
  };

  factory CardView.fromJson(Object? json) {
    final map = _jsonMap(json);
    return CardView(
      id: _string(map['id']),
      noteId: _string(map['noteId']),
      deckId: _string(map['deckId']),
      deckName: _string(map['deckName'] ?? ''),
      kind: CardKind.parse(_string(map['kind'] ?? 'basic')),
      front: _string(map['front'] ?? ''),
      back: _string(map['back'] ?? ''),
      tags: _string(map['tags'] ?? ''),
      clozeIndex: _int(map['clozeIndex']),
      scheduling: SchedulingState.fromJson(map),
    );
  }
}

final class ReviewLog {
  const ReviewLog({
    required this.id,
    required this.cardId,
    required this.rating,
    required this.reviewDurationMs,
    required this.reviewedAt,
    required this.previous,
    required this.next,
  });

  final String id;
  final String cardId;
  final Rating rating;
  final int reviewDurationMs;
  final int reviewedAt;
  final SchedulingState previous;
  final SchedulingState next;

  Map<String, Object?> toJson() => {
    'id': id,
    'cardId': cardId,
    'rating': rating.value,
    'reviewDurationMs': reviewDurationMs,
    'reviewedAt': reviewedAt,
    'previous': previous.toJson(),
    'next': next.toJson(),
  };

  factory ReviewLog.fromJson(Object? json) {
    final map = _jsonMap(json);
    return ReviewLog(
      id: _string(map['id']),
      cardId: _string(map['cardId']),
      rating: Rating.parse(_int(map['rating'])),
      reviewDurationMs: _int(map['reviewDurationMs']),
      reviewedAt: _int(map['reviewedAt']),
      previous: SchedulingState.fromJson(map['previous']),
      next: SchedulingState.fromJson(map['next']),
    );
  }
}

final class ActivityDay {
  const ActivityDay({required this.date, required this.count});
  final String date;
  final int count;
}

final class Dashboard {
  const Dashboard({
    required this.dueToday,
    required this.streak,
    required this.retention,
    required this.totalReviews,
    required this.activeDays,
    required this.activity,
  });

  final int dueToday;
  final int streak;
  final double retention;
  final int totalReviews;
  final int activeDays;
  final List<ActivityDay> activity;
}

/// The 0-100 home screen score and the three parts it is weighted from.
final class MemoryScore {
  const MemoryScore({
    required this.value,
    required this.memory,
    required this.punctuality,
    required this.activeDays,
    required this.windowDays,
    this.weeklyChange,
  });

  final int value;

  /// Mean current recall probability relative to the desired retention, 0-1.
  final double memory;

  /// Share of learned cards that are not overdue since yesterday or longer, 0-1.
  final double punctuality;
  final int activeDays;
  final int windowDays;

  /// Difference to the score recorded about a week ago; null without history.
  final int? weeklyChange;
}

final class Settings {
  const Settings({
    this.newCardsPerDay = 20,
    this.desiredRetention = 0.9,
    this.theme = 'system',
    this.language = 'de',
    this.aiBaseUrl = 'https://api.openai.com/v1',
    this.aiModel = 'gpt-4o-mini',
    this.notificationsEnabled = false,
    this.notificationHour = 18,
    this.notificationMinute = 0,
    this.notificationSkipWeekends = false,
  });

  final int newCardsPerDay;
  final double desiredRetention;
  final String theme;
  final String language;
  final String aiBaseUrl;
  final String aiModel;
  final bool notificationsEnabled;
  final int notificationHour;
  final int notificationMinute;
  final bool notificationSkipWeekends;

  Settings copyWith({
    int? newCardsPerDay,
    double? desiredRetention,
    String? theme,
    String? language,
  }) => Settings(
    newCardsPerDay: newCardsPerDay ?? this.newCardsPerDay,
    desiredRetention: desiredRetention ?? this.desiredRetention,
    theme: theme ?? this.theme,
    language: language ?? this.language,
    aiBaseUrl: aiBaseUrl,
    aiModel: aiModel,
    notificationsEnabled: notificationsEnabled,
    notificationHour: notificationHour,
    notificationMinute: notificationMinute,
    notificationSkipWeekends: notificationSkipWeekends,
  );

  Settings normalized() {
    if (desiredRetention < 0.5 || desiredRetention > 0.99) {
      throw const ValidationException(
        'INVALID_RETENTION',
        'Desired retention must be between 50 and 99 percent.',
      );
    }
    if (!{'de', 'en'}.contains(language)) {
      throw const ValidationException(
        'UNSUPPORTED_LANGUAGE',
        'Unsupported language.',
      );
    }
    if (notificationHour < 0 ||
        notificationHour > 23 ||
        notificationMinute < 0 ||
        notificationMinute > 59) {
      throw const ValidationException(
        'INVALID_NOTIFICATION_TIME',
        'Invalid notification time.',
      );
    }
    return Settings(
      newCardsPerDay: newCardsPerDay.clamp(0, 9999),
      desiredRetention: desiredRetention,
      theme: theme,
      language: language,
      aiBaseUrl: aiBaseUrl.replaceFirst(RegExp(r'/+$'), ''),
      aiModel: aiModel,
      notificationsEnabled: notificationsEnabled,
      notificationHour: notificationHour,
      notificationMinute: notificationMinute,
      notificationSkipWeekends: notificationSkipWeekends,
    );
  }

  Map<String, String> toValues() => {
    'new_cards_per_day': '$newCardsPerDay',
    'desired_retention': '$desiredRetention',
    'theme': theme,
    'language': language,
    'ai_base_url': aiBaseUrl,
    'ai_model': aiModel,
    'notifications_enabled': '$notificationsEnabled',
    'notification_hour': '$notificationHour',
    'notification_minute': '$notificationMinute',
    'notification_skip_weekends': '$notificationSkipWeekends',
  };
}
