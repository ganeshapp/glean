import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glean/core/theme/app_theme.dart';
import 'package:glean/data/api/hn_activity_parser.dart';
import 'package:glean/data/api/hn_api_service.dart';
import 'package:glean/data/api/hn_web_service.dart';
import 'package:glean/data/models/hn_activity.dart';
import 'package:glean/data/models/hn_comment.dart';
import 'package:glean/data/models/hn_story.dart';
import 'package:glean/features/activity/activity_screen.dart';
import 'package:glean/features/auth/auth_provider.dart';
import 'package:glean/features/bookmarks/bookmark_provider.dart';
import 'package:glean/features/comments/comments_screen.dart';
import 'package:glean/features/comments/widgets/comment_tile.dart';
import 'package:glean/features/feed/feed_provider.dart';
import 'package:glean/features/feed/feed_screen.dart';
import 'package:glean/features/feed/widgets/feed_category_drawer.dart';
import 'package:go_router/go_router.dart';

import 'github_flow_test.dart' show FakeAdapter;

const _account = '<a id="me" href="user?id=reader">reader</a> (1,234)';
String _page(
  String content, {
  String account = _account,
  String path = 'threads',
}) =>
    '<html op="$path"><body><span class="pagetop">$account</span>'
    '<table id="hnmain">$content</table></body></html>';

String _row(
  int id,
  String author,
  String body, {
  int depth = 0,
  String score = '',
}) => '''<tr class="athing comtr" id="$id"><td class="ind" indent="$depth"></td>
  <td><span class="comhead">$score <a href="user?id=$author">$author</a>
  <span class="age" title="2026-12-23T12:00:00"><a href="item?id=$id">2 hours ago</a></span>
  <span class="navs"> | <a href="item?id=98">parent</a>
  <span class="onstory">${depth == 0 ? ' | on: <a href="item?id=90" title="How to make a smaller search index">How to make...</a>' : ''}</span>
  </span></span><div class="commtext">$body</div></td></tr>''';

final _comments = _page(
  [
    _row(
      100,
      'reader',
      'Could the dictionary fit in memory?',
      score: '<span id="score_100" class="score">7 points</span>',
    ),
    _row(101, 'writer', 'It fits on my phone.', depth: 1),
    _row(
      103,
      'reader',
      'That makes sense. I’ll try it with a larger collection.',
      depth: 2,
      score: '1 point by',
    ),
    _row(102, 'other', 'Another answer.', depth: 1),
    '<tr><td><a href="threads?id=reader&amp;next=99" class="morelink">More</a></td></tr>',
  ].join(),
);
final _submissions = _page('''
  <tr class="athing submission" id="90"><td><span class="titleline"><a href="https://example.org">Maps &amp; lists</a></span></td></tr>
  <tr><td class="subtext"><span class="score">32 points</span> by <a href="user?id=reader">reader</a>
  <span class="age">4 days ago</span></td></tr>
  <tr><td><a href="submitted?id=reader&amp;next=12&amp;n=31" class="morelink">More</a></td></tr>
''', path: 'submitted');

HnActivityPage _parse(
  String source, [
  ActivitySection section = ActivitySection.comments,
]) => parseActivityPage((source: source, username: 'reader', section: section));

class _Web extends Fake implements HnWebService {
  final requests = <ActivityCursor?>[];
  bool fail = false;
  String comments = _comments;
  @override
  Future<HnActivityPage> activity(
    String username,
    ActivitySection section, {
    ActivityCursor? cursor,
  }) async {
    requests.add(cursor);
    if (fail) throw Exception('no network');
    if (section == ActivitySection.submissions) {
      return _parse(_submissions, section);
    }
    if (cursor == null) return _parse(comments);
    return _parse(
      _page(
        _row(97, 'reader', 'Earlier post') +
            _row(100, 'reader', 'Could the dictionary fit in memory?'),
      ),
    );
  }

  @override
  Future<void> logout() async {}

  @override
  Future<bool> reply(int parentId, String text) async {
    comments = _page(_row(108, 'reader', text, score: '1 point by'));
    return true;
  }
}

class _Api extends Fake implements HnApiService {
  final requests = <int>[];
  @override
  Future<int?> getKarma(String username) async => 1234;
  @override
  Future<HnComment?> getComment(int id) async {
    requests.add(id);
    return HnComment(
      id: id,
      parent: 90,
      time: 1798027200,
      by: id == 100 ? 'reader' : 'writer',
      text:
          id == 100
              ? 'Could the dictionary fit in memory?'
              : 'It fits on my phone.',
      kids: id == 100 ? [101] : [],
    );
  }

  @override
  Future<HnStory?> getStory(int id) async {
    requests.add(id);
    return HnStory(
      id: id,
      title: 'Original discussion',
      by: 'writer',
      time: 1798027000,
    );
  }
}

class _Auth extends AuthNotifier {
  _Auth(super.repo, String? name) {
    state = AuthState(username: name);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'nested own replies keep their story and sort before older comments',
    () {
      final page = _parse(_comments);
      expect(page.signedIn, isTrue);
      expect(page.karma, 1234);
      expect(page.items.map((i) => i.id), [103, 100]);
      expect(page.items.first.comment!.parent, 101);
      expect(page.items.first.storyId, 90);
      expect(page.items.first.title, 'How to make a smaller search index');
      expect(page.items.first.scoreLabel, '1 point');
      expect(page.items.last.points, 7);
      expect(page.items.last.comment!.kids, [101, 102]);
      expect(page.more, (next: 99, n: null));
    },
  );

  test(
    'missing, zero, and negative points are distinct and account-specific',
    () {
      expect(
        _parse(_page(_row(100, 'reader', '12 points'))).items.single.points,
        isNull,
      );
      for (final score in [0, -2]) {
        expect(
          _parse(
            _page(_row(100, 'reader', 'Hello', score: '$score points by')),
          ).items.single.points,
          score,
        );
      }
      for (final account in [
        'login',
        '<a href="user?id=another">another</a> (900)',
      ]) {
        final page = _parse(_comments.replaceFirst(_account, account));
        expect(page.signedIn, isFalse);
        expect(page.karma, isNull);
        expect(page.items.first.scoreLabel, 'Score unavailable');
      }
      expect(() => _parse('Service unavailable'), throwsFormatException);
      expect(_parse(_page('')).items, isEmpty);
    },
  );

  test('submissions keep the discussion ID, title, score and next offset', () {
    final page = _parse(_submissions, ActivitySection.submissions);
    expect(page.items.single.id, 90);
    expect(page.items.single.title, 'Maps & lists');
    expect(page.items.single.points, 32);
    expect(page.more, (next: 12, n: 31));
  });

  test(
    'activity restores the HN cookie and requests only HN numeric page cursors',
    () async {
      FlutterSecureStorage.setMockInitialValues({'hn_cookie': 'reader&test'});
      final dio = Dio(BaseOptions(baseUrl: 'https://news.ycombinator.com'));
      dio.httpClientAdapter = FakeAdapter((request) async {
        expect(request.uri.host, 'news.ycombinator.com');
        expect(request.uri.path, '/submitted');
        expect(request.uri.queryParameters, {
          'id': 'reader',
          'next': '12',
          'n': '31',
        });
        expect(request.headers['cookie'], contains('reader&test'));
        expect(request.followRedirects, isFalse);
        return ResponseBody.fromString(_submissions, 200);
      });
      final page = await HnWebService(dio: dio).activity(
        'reader',
        ActivitySection.submissions,
        cursor: (next: 12, n: 31),
      );
      expect(page.items.single.id, 90);
    },
  );

  late _Api api;
  late _Web web;
  late GoRouter router;
  Future<void> mount(
    WidgetTester t, {
    String? name = 'reader',
    bool drawer = false,
  }) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    api = _Api();
    web = _Web();
    router = GoRouter(
      initialLocation: drawer ? '/' : '/activity',
      routes: [
        GoRoute(
          path: '/',
          builder:
              (_, __) => Scaffold(
                appBar: AppBar(),
                drawer: FeedCategoryDrawer(
                  selectedCategory: FeedCategory.top,
                  onCategorySelected: (_) {},
                ),
              ),
        ),
        GoRoute(path: '/activity', builder: (_, __) => const ActivityScreen()),
        GoRoute(
          path: '/comments/:id',
          builder:
              (_, state) => CommentsScreen(
                storyId: int.parse(state.pathParameters['id']!),
                focus: state.extra as HnActivityItem?,
              ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          hnWebServiceProvider.overrideWithValue(web),
          hnApiServiceProvider.overrideWithValue(api),
          authNotifierProvider.overrideWith(
            (ref) => _Auth(ref.watch(authRepositoryProvider), name),
          ),
          bookmarkedItemIdsProvider.overrideWithValue({}),
        ],
        child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'drawer shows karma and a tap opens the exact comment and replies first',
    (t) async {
      await mount(t, drawer: true);
      await t.tap(find.byTooltip('Open navigation menu'));
      await t.pumpAndSettle();
      expect(find.text('reader · 1234 karma'), findsOneWidget);
      await t.tap(find.text('My activity'));
      await t.pumpAndSettle();
      expect(find.text('1234 karma'), findsOneWidget);
      expect(find.text('7 points'), findsOneWidget);
      expect(find.text('2 replies'), findsOneWidget);
      await t.tap(find.text('Could the dictionary fit in memory?'));
      await t.pumpAndSettle();
      expect(find.byType(CommentTile), findsNWidgets(2));
      expect(find.text('7 points'), findsOneWidget);
      expect(api.requests, [100, 101]);
      await t.tap(find.text('Full discussion'));
      await t.pumpAndSettle();
      expect(find.text('Original discussion'), findsOneWidget);
      expect(api.requests, [100, 101, 90]);
      router.pop();
      await t.pumpAndSettle();
      expect(find.byType(CommentTile), findsNWidgets(2));
    },
  );

  testWidgets(
    'older pages deduplicate, refresh retries current page, submissions open stories',
    (t) async {
      await mount(t);
      web.fail = true;
      await t.tap(find.byTooltip('Refresh activity'));
      await t.pumpAndSettle();
      web.fail = false;
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(web.requests.last, isNull);
      await t.tap(find.text('Older comments'));
      await t.pumpAndSettle();
      expect(web.requests.last, (next: 99, n: null));
      expect(find.text('Earlier post'), findsOneWidget);
      expect(find.text('Could the dictionary fit in memory?'), findsOneWidget);
      await t.tap(find.text('Submissions'));
      await t.pumpAndSettle();
      expect(find.text('Earlier post'), findsNothing);
      await t.tap(find.text('Maps & lists'));
      await t.pumpAndSettle();
      expect(api.requests, [90]);
    },
  );

  testWidgets('reply confirmation opens fresh activity with the new comment', (
    t,
  ) async {
    await mount(t);
    await t.tap(find.text('Could the dictionary fit in memory?'));
    await t.pumpAndSettle();
    await t.longPress(find.byType(CommentTile).last);
    await t.pumpAndSettle();
    await t.tap(find.text('Reply'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Another thought');
    await t.tap(find.text('SEND'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(SnackBarAction, 'My activity'));
    await t.pumpAndSettle();
    expect(find.text('Another thought'), findsOneWidget);
  });

  testWidgets(
    'signed-out users get a login prompt without any activity requests',
    (t) async {
      await mount(t, name: null);
      expect(web.requests, isEmpty);
      await t.tap(find.text('Sign in to Hacker News'));
      await t.pumpAndSettle();
      expect(find.text('Username'), findsOneWidget);
    },
  );

  testWidgets(
    'an expired session keeps public activity visible and invites sign-in',
    (t) async {
      await mount(t);
      web.comments = _comments.replaceFirst(_account, 'login');
      await t.tap(find.byTooltip('Refresh activity'));
      await t.pumpAndSettle();
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('Score unavailable'), findsNWidgets(2));
      expect(find.text('1234 karma'), findsOneWidget);
      final container = ProviderScope.containerOf(
        t.element(find.byType(ActivityScreen)),
      );
      await container.read(authNotifierProvider.notifier).logout();
      await t.pumpAndSettle();
      expect(find.text('1234 karma'), findsNothing);
      expect(find.text('Sign in to Hacker News'), findsOneWidget);
    },
  );
}
