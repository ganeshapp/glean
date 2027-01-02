import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import '../models/hn_activity.dart';
import '../models/hn_comment.dart';

// Only the signed-in HN site can supply points for the author's comments.
// Parse the whole page off the UI thread. Busy threads can have hundreds of replies.
HnActivityPage parseActivityPage(
  ({String source, String username, ActivitySection section}) input,
) {
  final doc = html.parse(input.source);
  final username = input.username;
  final section = input.section;
  if (doc.documentElement?.attributes['op'] != section.path ||
      doc.querySelector('#hnmain') == null) {
    throw const FormatException('Unexpected Hacker News page');
  }

  final me =
      doc.querySelector('#me') ??
      doc.querySelector('.pagetop a[href^="user?id="]');
  final signedIn = me?.text.trim() == username;
  final karma =
      signedIn
          ? int.tryParse(
            RegExp(
                  r'\((-?[\d,]+)\)',
                ).firstMatch(me!.parent!.text)?.group(1)?.replaceAll(',', '') ??
                '',
          )
          : null;
  final items =
      section == ActivitySection.comments
          ? _comments(doc, username, signedIn)
          : _submissions(doc, username);

  // Never pass a link from HTML directly to the authenticated client.
  final query = _link(doc.querySelector('a.morelink'))?.queryParameters;
  final next = int.tryParse(query?['next'] ?? '');
  return HnActivityPage(
    items: items,
    signedIn: signedIn,
    karma: karma,
    more:
        next == null || next < 1 || query?['id'] != username
            ? null
            : (next: next, n: int.tryParse(query?['n'] ?? '')),
  );
}

Uri? _link(Element? link) => Uri.tryParse(link?.attributes['href'] ?? '');
int? _itemId(Element? link) =>
    int.tryParse(_link(link)?.queryParameters['id'] ?? '');

int? _points(Element metadata) {
  final score = metadata.querySelector('.score, [id^="score_"]');
  final match = RegExp(r'(-?\d+)\s+points?\b').firstMatch(
    (score?.text ?? metadata.text.split('|').first).replaceAll('−', '-'),
  );
  return int.tryParse(match?.group(1) ?? '');
}

List<HnActivityItem> _comments(Document doc, String username, bool signedIn) {
  final own = <int, HnActivityItem>{};
  final ancestors = <int, int>{};
  int? storyId;
  String title = '';
  for (final row in doc.querySelectorAll('tr.comtr')) {
    final id = int.tryParse(row.id);
    if (id == null) continue;
    final depth =
        int.tryParse(row.querySelector('.ind')?.attributes['indent'] ?? '') ??
        0;
    final head = row.querySelector('.comhead');
    if (depth == 0) {
      ancestors.clear();
      final story = head?.querySelector('.onstory a');
      storyId =
          _itemId(story) ??
          _itemId(head?.querySelector('a[href*="#"][href^="item?id="]'));
      title =
          story?.attributes['title'] ??
          story?.text.trim() ??
          'Hacker News discussion';
    }
    final parentId = ancestors[depth - 1];
    ancestors[depth] = id;
    final body = row.querySelector('.commtext');
    if (head == null || body == null) continue;
    if (parentId != null) own[parentId]?.comment?.kids.add(id);
    final author = head.querySelector('a[href^="user?id="]');
    if (_link(author)?.queryParameters['id'] != username) continue;
    final age = head.querySelector('.age');
    final stamp = age?.attributes['title']?.split(' ').first;
    final date =
        stamp == null
            ? null
            : DateTime.tryParse(stamp.endsWith('Z') ? stamp : '${stamp}Z');
    own[id] = HnActivityItem(
      storyId: storyId,
      title: title,
      age: age?.text.trim() ?? '',
      points: signedIn ? _points(head) : null,
      comment: HnComment(
        id: id,
        by: username,
        parent: parentId ?? _itemId(head.querySelector('.navs a')) ?? 0,
        text: body.innerHtml,
        time: (date?.millisecondsSinceEpoch ?? 0) ~/ 1000,
        kids: <int>[],
      ),
    );
  }
  // HN nests some of the author's replies under older comments.
  return own.values.toList()..sort((a, b) => b.id.compareTo(a.id));
}

List<HnActivityItem> _submissions(Document doc, String username) {
  final items = <HnActivityItem>[];
  for (final row in doc.querySelectorAll('tr.athing')) {
    final id = int.tryParse(row.id);
    final title = row.querySelector('.titleline > a');
    final meta = row.nextElementSibling?.querySelector('.subtext');
    if (id == null || title == null || meta == null) continue;
    final author = meta.querySelector('a[href^="user?id="]');
    if (_link(author)?.queryParameters['id'] != username) continue;
    items.add(
      HnActivityItem(
        storyId: id,
        title: title.text.trim(),
        age: meta.querySelector('.age')?.text.trim() ?? '',
        points: _points(meta),
      ),
    );
  }
  return items;
}
