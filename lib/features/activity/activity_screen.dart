import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/hn_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/content_utils.dart';
import '../../data/models/hn_activity.dart';
import '../auth/auth_provider.dart';
import '../auth/login_dialog.dart';
import '../feed/feed_provider.dart';

final karmaProvider = FutureProvider.autoDispose.family<int?, String>(
  (ref, username) => ref.watch(hnApiServiceProvider).getKarma(username),
);

class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authNotifierProvider);
    if (!auth.isLoggedIn) {
      return Scaffold(
        appBar: AppBar(title: const Text('My activity')),
        body: Center(
          child: FilledButton.icon(
            onPressed: () => LoginDialog.show(context),
            icon: const Icon(Icons.login),
            label: const Text('Sign in to Hacker News'),
          ),
        ),
      );
    }
    return _ActivityFeed(
      key: ValueKey(auth.username),
      username: auth.username!,
    );
  }
}

class _ActivityFeed extends ConsumerStatefulWidget {
  const _ActivityFeed({super.key, required this.username});
  final String username;

  @override
  ConsumerState<_ActivityFeed> createState() => _ActivityFeedState();
}

class _ActivityFeedState extends ConsumerState<_ActivityFeed> {
  ActivitySection section = ActivitySection.comments;
  final items = <int, HnActivityItem>{};
  ActivityCursor? more;
  ActivityCursor? failedCursor;
  bool loading = false, failed = false, expired = false;
  int? karma;
  int request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({ActivityCursor? cursor}) async {
    final current = ++request;
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final page = await ref
          .read(hnWebServiceProvider)
          .activity(widget.username, section, cursor: cursor);
      if (!mounted || request != current) return;
      setState(() {
        final sessionExpired = !page.signedIn;
        if (cursor == null || expired != sessionExpired) items.clear();
        for (final item in page.items) {
          items[item.id] = item;
        }
        more = page.more == cursor ? null : page.more;
        karma = page.karma;
        expired = sessionExpired;
        loading = false;
      });
    } catch (_) {
      if (mounted && current == request) {
        setState(() {
          failed = true;
          failedCursor = cursor;
          loading = false;
        });
      }
    }
  }

  Future<void> _refresh() {
    ref.invalidate(karmaProvider(widget.username));
    return _load();
  }

  void _select(ActivitySection next) {
    if (next == section) return;
    section = next;
    items.clear();
    more = null;
    _load();
  }

  Future<void> _login() async {
    final ok = await LoginDialog.show(context);
    if (mounted &&
        ok == true &&
        ref.read(authNotifierProvider).username == widget.username) {
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final score =
        karma ?? ref.watch(karmaProvider(widget.username)).valueOrNull;
    final entries = items.values.toList();
    if (section == ActivitySection.comments) {
      entries.sort((a, b) => b.id.compareTo(a.id));
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('My activity'),
        actions: [
          IconButton(
            tooltip: 'Refresh activity',
            icon: const Icon(Icons.refresh),
            onPressed: loading ? null : _refresh,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Row(
                children: [
                  const Icon(Icons.person_outline, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.username,
                      style: Theme.of(context).textTheme.titleMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    score == null ? 'Karma —' : '$score karma',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<ActivitySection>(
                expandedInsets: EdgeInsets.zero,
                showSelectedIcon: false,
                segments: [
                  for (final tab in ActivitySection.values)
                    ButtonSegment(value: tab, label: Text(tab.label)),
                ],
                selected: {section},
                onSelectionChanged: (value) => _select(value.single),
              ),
            ),
            const SizedBox(height: 6),
            if (loading && items.isNotEmpty) const LinearProgressIndicator(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: ListView.builder(
                  key: ValueKey(section),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                  itemCount: entries.length + 2,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      if (expired) {
                        return ListTile(
                          title: const Text(
                            'Sign in again to see your comment points.',
                          ),
                          trailing: TextButton(
                            onPressed: _login,
                            child: const Text('Sign in'),
                          ),
                        );
                      }
                      return const SizedBox.shrink();
                    }
                    if (index <= entries.length) {
                      return _ActivityCard(item: entries[index - 1]);
                    }
                    if (failed) {
                      return Column(
                        children: [
                          const SizedBox(height: 24),
                          const Text(
                            'Couldn’t load activity from Hacker News.',
                          ),
                          TextButton(
                            onPressed: () => _load(cursor: failedCursor),
                            child: const Text('Retry'),
                          ),
                        ],
                      );
                    }
                    if (loading) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.all(32),
                          child: CircularProgressIndicator(),
                        ),
                      );
                    }
                    if (more != null) {
                      return TextButton(
                        onPressed: () => _load(cursor: more),
                        child: Text('Older ${section.label.toLowerCase()}'),
                      );
                    }
                    if (items.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          'No ${section.label.toLowerCase()} yet.',
                          textAlign: TextAlign.center,
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.item});
  final HnActivityItem item;

  @override
  Widget build(BuildContext context) {
    final comment = item.comment;
    final count = comment?.kids.length ?? 0;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () {
          if (item.storyId == null) {
            launchUrl(
              Uri.parse(HnConstants.itemUrl(item.id)),
              mode: LaunchMode.externalApplication,
            );
          } else {
            context.push(
              '/comments/${item.storyId}',
              extra: comment == null ? null : item,
            );
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (comment != null) ...[
                const SizedBox(height: 8),
                Text(
                  plainText(comment.text ?? ''),
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, height: 1.4),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(
                          item.scoreLabel,
                          style: TextStyle(
                            color:
                                item.points == null
                                    ? AppColors.textSecondary
                                    : AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (comment != null)
                          Text('$count ${count == 1 ? "reply" : "replies"}'),
                        if (item.age.isNotEmpty)
                          Text(
                            item.age,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
