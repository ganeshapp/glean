import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glean/data/models/hn_comment.dart';
import 'package:glean/features/comments/comment_provider.dart';
import 'package:glean/features/comments/widgets/comment_tile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final opened = <String>[];
  int toggles = 0;
  int holds = 0;
  setUp(() {
    opened.clear();
    toggles = 0;
    holds = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'launch');
      opened.add(call.arguments['url'] as String);
      return true;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> show(
    WidgetTester t,
    String text, {
    double width = 360,
    double scale = 1,
    bool collapsed = false,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: CommentTile(
                  node: CommentNode(
                    comment: HnComment(
                      id: 12,
                      by: 'alice',
                      time: 1710000000,
                      parent: 1,
                      text: text,
                    ),
                    depth: 1,
                    isCollapsed: collapsed,
                  ),
                  onToggleCollapse: () => toggles++,
                  onLongPress: () => holds++,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  List<Rect> boxes(WidgetTester t, String label) {
    final body = t.renderObject<RenderParagraph>(
      find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().contains(label),
      ),
    );
    final start = body.text.toPlainText().indexOf(label);
    return body
        .getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: start + label.length),
        )
        .map((box) => box.toRect().shift(body.localToGlobal(Offset.zero)))
        .toList();
  }

  testWidgets(
    'a near miss opens the URL once, and ordinary taps still collapse',
    (t) async {
      await show(
        t,
        'More information at <a href="https://example.org/a?x=2&amp;y=3">docs</a>.',
      );
      final link = boxes(t, 'docs').single;
      for (final point in [
        link.center,
        link.centerRight + const Offset(9, 0),
        link.bottomCenter + const Offset(0, 6),
      ]) {
        await t.tapAt(point);
        await t.pump();
      }
      expect(opened, List.filled(3, 'https://example.org/a?x=2&y=3'));
      expect(toggles, 0);
      await t.tapAt(boxes(t, 'More').single.center);
      await t.tap(find.text('alice'));
      expect(toggles, 2);
      await t.longPressAt(link.center);
      await t.longPressAt(link.centerRight + const Offset(6, 0));
      expect(holds, 2);
      expect(toggles, 2);
      expect(opened.length, 3);
    },
  );

  testWidgets(
    'picks the closest link when short references have overlapping targets',
    (t) async {
      await show(
        t,
        'See <a href="https://example.org/a">[1]</a> - <a href="https://example.org/b">[2]</a>.',
      );
      final first = boxes(t, '[1]').single;
      final second = boxes(t, '[2]').single;
      await t.tapAt(second.centerLeft - const Offset(4, 0));
      await t.tapAt(first.centerRight + const Offset(4, 0));
      expect(opened, ['https://example.org/b', 'https://example.org/a']);
      expect(toggles, 0);
    },
  );

  testWidgets('wrapped links follow reflow and leave nearby plain lines alone', (
    t,
  ) async {
    const title = 'Read this longer reference to the manual';
    const body =
        'Try this:<br><a href="https://example.org/manual">$title</a><br>Other text to collapse';
    for (final scale in [1.0, 1.5]) {
      await show(t, body, width: 250, scale: scale);
      final lines = boxes(t, title);
      expect(lines.length, greaterThan(1));
      await t.tapAt(lines.last.centerRight + const Offset(7, 0));
      await t.tapAt(boxes(t, 'Other').single.center);
      await t.pump();
    }
    expect(opened, List.filled(2, 'https://example.org/manual'));
    expect(toggles, 2);
  });

  testWidgets('collapsed and reused tiles never retain stale targets', (
    t,
  ) async {
    const text = '<a href="https://example.org/old">Details</a>';
    await show(t, text);
    await show(t, text, collapsed: true);
    await t.tap(find.text('alice'));
    await show(t, text.replaceFirst('/old', '/new'));
    await t.tapAt(boxes(t, 'Details').single.centerRight + const Offset(5, 0));
    await show(t, 'Details');
    await t.tapAt(boxes(t, 'Details').single.center);
    expect(toggles, 2);
    expect(opened, ['https://example.org/new']);
  });
}
