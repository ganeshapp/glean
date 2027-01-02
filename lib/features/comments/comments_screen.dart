import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/utils/content_utils.dart';
import '../capture/save_actions.dart';
import '../exports/exports_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/hn_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/bookmark.dart';
import '../../data/models/hn_activity.dart';
import '../auth/auth_provider.dart';
import '../auth/login_dialog.dart';
import '../bookmarks/bookmark_provider.dart';
import '../feed/widgets/typography_bar.dart';
import 'comment_provider.dart';
import 'widgets/comment_actions_sheet.dart';
import 'widgets/comment_tile.dart';
import 'widgets/op_header.dart';

class CommentsScreen extends ConsumerStatefulWidget {
  const CommentsScreen({super.key, required this.storyId, this.focus});

  final int storyId;
  final HnActivityItem? focus;

  @override
  ConsumerState<CommentsScreen> createState() => _CommentsScreenState();
}

class _CommentsScreenState extends ConsumerState<CommentsScreen> {
  bool _showTypography = false;
  late final _provider = commentsNotifierProvider((
    storyId: widget.storyId,
    focus: widget.focus?.comment,
  ));

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(_provider.notifier).load();
    });
  }

  Future<void> _requireAuth(Future<void> Function() action) async {
    final isLoggedIn = ref.read(authNotifierProvider).isLoggedIn;
    if (!isLoggedIn) {
      final result = await LoginDialog.show(context);
      if (result != true) return;
    }
    await action();
  }

  void _onCommentAction(CommentAction action, CommentNode node) {
    switch (action) {
      case CommentAction.copyText:
        Clipboard.setData(
          ClipboardData(text: plainText(node.comment.text ?? '')),
        );
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Comment copied')));
      case CommentAction.selectText:
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder:
              (ctx) => SafeArea(
                child: SizedBox(
                  height: MediaQuery.of(ctx).size.height * .75,
                  child: Column(
                    children: [
                      ListTile(
                        title: const Text('Select and copy'),
                        subtitle: const Text(
                          'Long press the text to select just the lines you want.',
                        ),
                        trailing: IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close),
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(20),
                          child: SelectableText(
                            plainText(node.comment.text ?? ''),
                            style: const TextStyle(fontSize: 16, height: 1.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        );
      case CommentAction.upvote:
        _requireAuth(() async {
          final repo = ref.read(authRepositoryProvider);
          final ok = await repo.upvote(node.comment.id);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(ok ? 'Upvoted' : 'Failed to upvote')),
            );
          }
        });
      case CommentAction.downvote:
        _requireAuth(() async {
          final repo = ref.read(authRepositoryProvider);
          final ok = await repo.downvote(node.comment.id);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(ok ? 'Downvoted' : 'Failed to downvote')),
            );
          }
        });
      case CommentAction.reply:
        _requireAuth(() async {
          await _showReplyDialog(node.comment.id);
        });
      case CommentAction.shareLink:
        final url = HnConstants.itemUrl(node.comment.id);
        Share.share(url);
      case CommentAction.authorProfile:
        final url = HnConstants.userUrl(node.comment.by);
        _openUrl(url);
      case CommentAction.sendText:
        final text = _stripHtml(node.comment.text ?? '');
        if (text.isNotEmpty) {
          Share.share(
            '$text\n\n-- ${node.comment.by}\n${HnConstants.itemUrl(node.comment.id)}',
          );
        }
      case CommentAction.bookmark:
        _toggleCommentBookmark(node);
    }
  }

  Future<void> _showReplyDialog(int parentId) async {
    var draft = '';
    final result = await showDialog<String>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Reply'),
            content: TextField(
              textCapitalization: TextCapitalization.sentences,
              onChanged: (value) => draft = value,
              maxLines: 5,
              decoration: const InputDecoration(
                hintText: 'Write your reply...',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('CANCEL'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, draft),
                child: const Text('SEND'),
              ),
            ],
          ),
    );
    if (mounted && result != null && result.trim().isNotEmpty) {
      final repo = ref.read(authRepositoryProvider);
      final ok = await repo.reply(parentId, result.trim());
      if (mounted) {
        final router = GoRouter.maybeOf(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ok ? 'Reply sent' : 'Failed to send reply'),
            action:
                ok && router != null
                    ? SnackBarAction(
                      label: 'My activity',
                      onPressed: () => router.push('/activity'),
                    )
                    : null,
          ),
        );
        if (ok) {
          ref.read(_provider.notifier).load();
        }
      }
    }
  }

  Future<void> _toggleArticleBookmark() async {
    final story = ref.read(_provider).story;
    if (story != null) await SaveActions.story(context, ref, story);
  }

  void _toggleCommentBookmark(CommentNode node) async {
    await SaveActions.toggle(
      context,
      ref,
      Bookmark(
        type: BookmarkType.hnComment,
        contentText: plainText(node.comment.text ?? ''),
        contentUrl: HnConstants.itemUrl(node.comment.id),
        hnItemId: node.comment.id,
        hnUrl: HnConstants.itemUrl(widget.storyId),
        author: node.comment.by,
      ),
    );
  }

  String _stripHtml(String html) => plainText(html);

  Future<void> _openUrl(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  void _handleOverflowAction(String value) {
    switch (value) {
      case 'export':
        queueDiscussionExport(
          context,
          ref,
          widget.storyId,
          ref.read(_provider).story?.title ?? 'HN discussion',
        );
      case 'refresh':
        ref.read(_provider.notifier).load();
      case 'upvote':
        _requireAuth(() async {
          final repo = ref.read(authRepositoryProvider);
          final ok = await repo.upvote(widget.storyId);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(ok ? 'Upvoted' : 'Failed to upvote')),
            );
          }
        });
      case 'reply':
        _requireAuth(() => _showReplyDialog(widget.storyId));
      case 'share':
        final url = HnConstants.itemUrl(widget.storyId);
        Share.share(url);
      case 'typography':
        setState(() => _showTypography = !_showTypography);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(_provider);
    final focus = widget.focus;
    final isBookmarked = ref.watch(isItemBookmarkedProvider(widget.storyId));

    return Scaffold(
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverAppBar(
            title: Text(focus == null ? 'Comments' : 'Comment thread'),
            floating: true,
            snap: true,
            actions:
                focus != null
                    ? [
                      IconButton(
                        tooltip: 'Open comment on Hacker News',
                        icon: const Icon(Icons.open_in_browser),
                        onPressed:
                            () => _openUrl(HnConstants.itemUrl(focus.id)),
                      ),
                    ]
                    : [
                      IconButton(
                        icon: const Icon(Icons.open_in_browser),
                        onPressed:
                            () => _openUrl(HnConstants.itemUrl(widget.storyId)),
                      ),
                      IconButton(
                        tooltip:
                            isBookmarked
                                ? 'Remove saved article'
                                : 'Save article',
                        icon: Icon(
                          isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                        ),
                        onPressed: _toggleArticleBookmark,
                      ),
                      PopupMenuButton<String>(
                        onSelected: _handleOverflowAction,
                        itemBuilder:
                            (context) => const [
                              PopupMenuItem(
                                value: 'export',
                                child: Text('Export discussion for AI'),
                              ),
                              PopupMenuItem(
                                value: 'refresh',
                                child: Text('Refresh'),
                              ),
                              PopupMenuItem(
                                value: 'upvote',
                                child: Text('Upvote'),
                              ),
                              PopupMenuItem(
                                value: 'reply',
                                child: Text('Reply'),
                              ),
                              PopupMenuItem(
                                value: 'share',
                                child: Text('Share link'),
                              ),
                              PopupMenuItem(
                                value: 'typography',
                                child: Text('Typography'),
                              ),
                            ],
                      ),
                    ],
          ),
          if (focus != null)
            SliverToBoxAdapter(
              child: ListTile(
                title: Text(
                  focus.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                subtitle: const Text(
                  'Full discussion',
                  style: TextStyle(color: AppColors.primary),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/comments/${widget.storyId}'),
              ),
            ),
          if (_showTypography)
            SliverToBoxAdapter(
              child: TypographyBar(
                onDone: () => setState(() => _showTypography = false),
              ),
            ),
          _buildSliverBody(state),
        ],
      ),
    );
  }

  Widget _buildSliverBody(CommentsState state) {
    if (state.isLoading && state.commentTree.isEmpty && state.story == null) {
      return const SliverFillRemaining(
        child: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (state.error != null && state.story == null) {
      return SliverFillRemaining(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 48,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: 16),
              Text(
                state.error!,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => ref.read(_provider.notifier).load(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final flatList = _flattenTree(state.commentTree);
    final bookmarkedIds = ref.watch(bookmarkedItemIdsProvider);

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (index == 0 && state.story != null) {
            return OpHeader(story: state.story!);
          }
          if (state.isLoading && flatList.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(32),
              child: Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
            );
          }
          final nodeIndex = index - (state.story == null ? 0 : 1);
          if (nodeIndex >= flatList.length) {
            return const LinearProgressIndicator();
          }
          final node = flatList[nodeIndex];
          final isCommentBookmarked = bookmarkedIds.contains(node.comment.id);
          return CommentTile(
            node: node,
            points:
                widget.focus?.id == node.comment.id
                    ? widget.focus?.points
                    : null,
            isBookmarked: isCommentBookmarked,
            onToggleCollapse: () {
              ref.read(_provider.notifier).toggleCollapse(node.comment.id);
            },
            onLongPress: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .85,
                ),
                builder:
                    (_) => CommentActionsSheet(
                      comment: node.comment,
                      isBookmarked: isCommentBookmarked,
                      onAction: (action) => _onCommentAction(action, node),
                    ),
              );
            },
          );
        },
        childCount:
            (state.story != null ? 1 : 0) +
            flatList.length +
            (state.isLoading ? 1 : 0),
      ),
    );
  }

  List<CommentNode> _flattenTree(List<CommentNode> nodes) {
    final result = <CommentNode>[];
    for (final node in nodes) {
      result.add(node);
      if (!node.isCollapsed) {
        result.addAll(_flattenTree(node.children));
      }
    }
    return result;
  }
}
