import 'hn_comment.dart';

enum ActivitySection {
  comments('Comments', 'threads'),
  submissions('Submissions', 'submitted');

  const ActivitySection(this.label, this.path);
  final String label;
  final String path;
}

typedef ActivityCursor = ({int next, int? n});

class HnActivityPage {
  const HnActivityPage({
    required this.items,
    required this.signedIn,
    this.karma,
    this.more,
  });

  final List<HnActivityItem> items;
  final bool signedIn;
  final int? karma;
  final ActivityCursor? more;
}

class HnActivityItem {
  const HnActivityItem({
    required this.storyId,
    required this.title,
    required this.age,
    this.points,
    this.comment,
  });

  final int? storyId;
  final String title;
  final String age;
  final int? points;
  final HnComment? comment;

  int get id => comment?.id ?? storyId!;
  String get scoreLabel =>
      points == null
          ? 'Score unavailable'
          : '$points ${points == 1 ? "point" : "points"}';
}
