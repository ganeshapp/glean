import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:glean/core/utils/markdown_generator.dart';
import 'package:glean/data/database/app_database.dart';

void main() {
  final issue = RoundupIssue(
    id: '2026-W49',
    title: 'A roundup',
    introduction: '',
    date: DateTime(2026, 12, 6),
    revision: 1,
  );
  RoundupCard card({
    String type = 'hnArticle',
    String url = 'https://example.com/story',
    String discussion = 'https://news.ycombinator.com/item?id=123',
    String excerpt = '',
    String author = 'reader',
    String blurb = '',
  }) => RoundupCard(
    id: 1,
    issueId: issue.id,
    position: 0,
    type: type,
    title: 'Story & idea',
    url: url,
    discussionUrl: discussion,
    excerpt: excerpt,
    author: author,
    blurb: blurb,
  );

  test(
    'article discussion icon shares its heading and precedes the optional thought',
    () {
      final items = [card(blurb: 'My thought. https://example.com/more')];
      final md = MarkdownGenerator.document(issue, items);
      final heading = md
          .split('\n')
          .firstWhere((line) => line.startsWith('###'));
      expect(
        heading,
        contains('[Story &amp; idea](<https://example.com/story>)'),
      );
      expect(heading, contains('class="hn-discussion"'));
      expect(
        heading,
        contains('href="https://news.ycombinator.com/item?id=123"'),
      );
      expect(heading, contains('aria-label="Hacker News discussion"'));
      expect(heading, contains('<svg'));
      expect(md, isNot(contains('[HN discussion]')));
      expect(
        md.indexOf('class="hn-discussion"'),
        lessThan(md.indexOf('My thought.')),
      );
      final preview = MarkdownGenerator.body(issue, items, forPreview: true);
      expect(
        preview.split('\n').first,
        contains(' · [HN](<https://news.ycombinator.com/item?id=123>)'),
      );
      expect(preview, isNot(contains('<svg')));
    },
  );

  test(
    'attribution is inside multiline quotes, linked to the comment, with thought outside',
    () async {
      final items = [
        card(),
        card(
          type: 'hnComment',
          url: 'https://news.ycombinator.com/item?id=456',
          excerpt:
              'First paragraph.\n\nSecond paragraph with https://example.com.',
          author: 'reader_name',
          blurb: 'My response.',
        ),
      ];
      final md = MarkdownGenerator.document(issue, items);
      expect(md, contains('> First paragraph.\n> \n> Second paragraph'));
      expect(
        md,
        contains(
          '\n>\n> — [reader\\_name](<https://news.ycombinator.com/item?id=456>)\n\nMy response.',
        ),
      );
      expect('class="hn-discussion"'.allMatches(md).length, 1);
      expect(md, isNot(contains('[HN discussion]')));
      final fixture = Platform.environment['GLEAN_LAYOUT_FIXTURE'];
      if (fixture != null) await File(fixture).writeAsString(md);
    },
  );

  test(
    'quotes without excerpts keep a source, and unsafe or duplicate links do not produce icons',
    () {
      expect(
        MarkdownGenerator.body(issue, [
          card(type: 'hnComment', excerpt: '', author: ''),
        ]),
        startsWith('> — [Source]'),
      );
      expect(
        MarkdownGenerator.body(issue, [
          card(discussion: 'javascript:alert(1)'),
        ]),
        isNot(contains('hn-discussion')),
      );
      expect(
        MarkdownGenerator.body(issue, [
          card(discussion: 'https://example.com/story'),
        ]),
        isNot(contains('hn-discussion')),
      );
      final md = MarkdownGenerator.document(issue, [
        card(
          discussion: 'https://news.ycombinator.com/item?id=123&x="{{test}}"',
        ),
      ]);
      expect(md, contains('&amp;x='));
      expect(md, isNot(contains('{{test}}')));
      expect(md, contains('&amp;x=%22%7B%7Btest%7D%7D%22'));
    },
  );
}
