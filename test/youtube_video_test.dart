import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glean/core/utils/markdown_generator.dart';
import 'package:glean/core/utils/youtube_video.dart';
import 'package:glean/data/database/app_database.dart';
import 'package:glean/data/repositories/backup_repository.dart';
import 'package:glean/data/repositories/roundup_repository.dart';

void main() {
  const id = 'FRxrnyYaNuc';

  test(
    'explicit Shorts use portrait even with a share query and trailing slash',
    () {
      for (final link in [
        'youtube.com/shorts/$id',
        'https://www.youtube.com/shorts/$id/?si=123',
        'https://m.youtube.com/shorts/$id?t=1m30s',
      ]) {
        expect(YouTubeVideo.parse(link)!.portrait, isTrue);
        expect(YouTubeVideo.parse(link, portrait: false)!.portrait, isFalse);
      }
    },
  );

  test('other YouTube formats default to landscape and accept an override', () {
    for (final link in [
      'https://youtu.be/$id',
      'https://youtube.com/watch?v=$id',
      'https://youtube.com/live/$id',
      'https://www.youtube-nocookie.com/embed/$id',
    ]) {
      expect(YouTubeVideo.parse(link)!.portrait, isFalse);
      expect(YouTubeVideo.parse(link, portrait: true)!.portrait, isTrue);
    }
    for (final link in [
      'https://youtube.com/shorts/$id/more',
      'https://youtu.be/$id/more',
      'https://youtube.com/shorts/%FF',
      'https://youtube.com.evil.test/shorts/$id',
      'https://evil@youtube.com/shorts/$id',
      'https://youtu.be/$id?t=%FF',
    ]) {
      expect(YouTubeVideo.parse(link), isNull);
    }
  });

  test('start editing keeps the video ID and unrelated share parameters', () {
    final link =
        YouTubeVideo.parse('https://youtube.com/watch?v=$id&si=abc&t=1m30s')!;
    expect(link.start, 90);
    expect(link.startLabel, '01:30');
    expect(link.withStart(0), 'https://youtube.com/watch?v=$id&si=abc');
    expect(link.withStart(20), 'https://youtube.com/watch?v=$id&si=abc&t=20s');
    final embed =
        YouTubeVideo.parse(
          'https://www.youtube-nocookie.com/embed/$id?start=11',
        )!;
    expect(
      embed.withStart(42),
      'https://www.youtube-nocookie.com/embed/$id?start=42',
    );
    final fragment = YouTubeVideo.parse('https://youtu.be/$id#t=1h2m3s')!;
    expect(fragment.startLabel, '1:02:03');
    expect(fragment.withStart(0), 'https://youtu.be/$id');
    expect(YouTubeVideo.parseStart('1:02:03'), 3723);
    expect(YouTubeVideo.parseStart('10:45'), 645);
    expect(YouTubeVideo.parseStart('01:75'), isNull);
    expect(YouTubeVideo.parseStart('100'), 100);
    expect(YouTubeVideo.parseStart(''), 0);
  });

  test('v4 cards default to Auto and manual choices survive backup', () async {
    final dir = await Directory.systemTemp.createTemp('glean-v4');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/library.db');
    final old = AppDatabase.forTesting(NativeDatabase(file));
    final issue = await RoundupRepository(old).ensureWeek();
    const url = 'https://youtube.com/shorts/FRxrnyYaNuc?t=30';
    await old
        .into(old.roundupCards)
        .insert(
          RoundupCardsCompanion.insert(
            issueId: issue.id,
            position: 0,
            type: 'video',
            url: const Value(url),
            blurb: const Value('My caption'),
          ),
        );
    await old.customStatement(
      'ALTER TABLE roundup_cards DROP COLUMN video_portrait',
    );
    await old.customStatement('PRAGMA user_version = 4');
    await old.close();

    final upgraded = AppDatabase.forTesting(NativeDatabase(file));
    addTearDown(upgraded.close);
    final drafts = RoundupRepository(upgraded);
    final original = (await drafts.cards(issue.id)).single;
    expect(original.videoPortrait, isNull);
    expect(original.url, url);
    final automatic = MarkdownGenerator.document(issue, [original]);
    expect(automatic, contains('data-youtube-shape="portrait"'));
    expect(automatic, contains('aspect-ratio:9/16'));
    expect(automatic, contains('max-width:360px'));
    expect(automatic, contains('/embed/FRxrnyYaNuc?start=30'));
    expect(automatic, contains('</div>\n\nMy caption\n\n<!-- roundup-item:'));
    final preview = MarkdownGenerator.body(issue, [original], forPreview: true);
    expect(preview, contains('Play on YouTube at 00:30 · Portrait · 9:16'));

    await drafts.editCard(
      original.copyWith(videoPortrait: const Value(false)),
      previous: original,
    );
    expect((await drafts.getIssue(issue.id)).revision, issue.revision + 1);
    final backup = BackupRepository(upgraded);
    final raw = await backup.export();
    await backup.restore(backup.validate(raw));
    final restored = (await drafts.cards(issue.id)).single;
    expect(restored.videoPortrait, false);
    final explicit = MarkdownGenerator.document(issue, [restored]);
    expect(explicit, contains('data-youtube-shape="landscape"'));
    expect(explicit, contains('aspect-ratio:16/9'));
    expect(explicit, isNot(contains('max-width:360px')));

    final legacy = jsonDecode(raw) as Map;
    legacy['cards'].first.remove('videoPortrait');
    expect(
      backup.validate(jsonEncode(legacy)).cards.single.videoPortrait,
      isNull,
    );
    await drafts.editCard(original, previous: restored);
    expect((await drafts.cards(issue.id)).single.videoPortrait, isNull);
  });
}
