import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/database/app_database.dart';
import '../capture/include_this_week_button.dart';
import 'bookmark_provider.dart';

class BookmarksScreen extends ConsumerStatefulWidget {
  const BookmarksScreen({super.key});
  @override
  ConsumerState<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends ConsumerState<BookmarksScreen> {
  String query = '';
  String filter = 'Saved';
  bool selecting = false, busy = false;
  final selectedIds = <int>{};

  void clearSelection() => setState(() {
    selecting = false;
    selectedIds.clear();
  });

  void toggleSelection(int id) {
    if (busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      selecting = true;
      if (!selectedIds.add(id)) selectedIds.remove(id);
    });
  }

  List<BookmarksTableData> visibleItems(List<BookmarksTableData> all) =>
      all
          .where(
            (b) =>
                (filter == 'Published'
                    ? b.isPublished
                    : b.archived == (filter == 'Archived')) &&
                (filter != 'With thoughts' ||
                    (b.summary?.isNotEmpty ?? false)) &&
                [
                  b.title,
                  b.contentText,
                  b.summary,
                  b.domain,
                  b.author,
                  b.contentUrl,
                ].whereType<String>().join(' ').toLowerCase().contains(query),
          )
          .toList();

  @override
  Widget build(BuildContext context) {
    final bookmarks = ref.watch(bookmarksStreamProvider);
    final list = visibleItems(bookmarks.valueOrNull ?? []);
    final selected = list.where((b) => selectedIds.contains(b.id)).toList();
    final allSelected = list.isNotEmpty && selected.length == list.length;
    return PopScope(
      canPop: !selecting && !busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) clearSelection();
      },
      child: Scaffold(
        appBar: AppBar(
          leading:
              selecting
                  ? IconButton(
                    tooltip: 'Cancel selection',
                    icon: const Icon(Icons.close),
                    onPressed: busy ? null : clearSelection,
                  )
                  : null,
          title: Text(selecting ? '${selected.length} selected' : 'Saved'),
          actions:
              selecting
                  ? [
                    IconButton(
                      tooltip: allSelected ? 'Deselect all' : 'Select all',
                      icon: Icon(
                        allSelected ? Icons.deselect : Icons.select_all,
                      ),
                      onPressed:
                          busy || list.isEmpty
                              ? null
                              : () => setState(() {
                                selectedIds.clear();
                                if (!allSelected) {
                                  selectedIds.addAll(list.map((b) => b.id));
                                }
                              }),
                    ),
                    if (filter != 'Archived')
                      IconButton(
                        tooltip: 'Archive selected',
                        icon: const Icon(Icons.archive_outlined),
                        onPressed:
                            busy || !selected.any((b) => !b.archived)
                                ? null
                                : () => changeArchive(
                                  selected.map((b) => b.id),
                                  true,
                                ),
                      ),
                    if (filter == 'Archived' || selected.any((b) => b.archived))
                      IconButton(
                        tooltip: 'Restore selected',
                        icon: const Icon(Icons.unarchive_outlined),
                        onPressed:
                            busy || !selected.any((b) => b.archived)
                                ? null
                                : () => changeArchive(
                                  selected.map((b) => b.id),
                                  false,
                                ),
                      ),
                  ]
                  : [
                    IconButton(
                      tooltip: 'Select items',
                      icon: const Icon(Icons.checklist),
                      onPressed:
                          list.isEmpty
                              ? null
                              : () => setState(() => selecting = true),
                    ),
                    IconButton(
                      tooltip: 'Settings and backup',
                      icon: const Icon(Icons.settings_outlined),
                      onPressed: () => context.push('/settings'),
                    ),
                  ],
        ),
        body: Column(
          children: [
            if (busy) const LinearProgressIndicator(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                enabled: !busy,
                onChanged:
                    (v) => setState(() {
                      query = v.toLowerCase();
                      selecting = false;
                      selectedIds.clear();
                    }),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search titles, excerpts, and your thoughts',
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children:
                    ['Saved', 'With thoughts', 'Published', 'Archived']
                        .map(
                          (f) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(f),
                              selected: filter == f,
                              onSelected:
                                  busy
                                      ? null
                                      : (_) => setState(() {
                                        filter = f;
                                        selecting = false;
                                        selectedIds.clear();
                                      }),
                            ),
                          ),
                        )
                        .toList(),
              ),
            ),
            Expanded(
              child: bookmarks.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error:
                    (_, _) => const Center(
                      child: Text('Could not load saved items.'),
                    ),
                data: (_) {
                  if (list.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          query.isNotEmpty
                              ? 'No matches. Try another search.'
                              : filter == 'Archived'
                              ? 'Archived items appear here.'
                              : filter == 'Published'
                              ? 'Items from published roundups appear here.'
                              : 'Save from HN or share a link from another app. Long-press items to archive several at once.',
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (_, i) => card(list[i]),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget card(BookmarksTableData b) {
    final selected = selectedIds.contains(b.id);
    return Dismissible(
      key: ValueKey('${b.id}-${b.archived}'),
      direction:
          selecting || busy
              ? DismissDirection.none
              : DismissDirection.endToStart,
      background: Container(
        color: Theme.of(context).colorScheme.surface,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.all(20),
        child: Icon(b.archived ? Icons.unarchive : Icons.archive),
      ),
      confirmDismiss: (_) async {
        await changeArchive([b.id], !b.archived);
        return false;
      },
      child: Semantics(
        selected: selecting ? selected : null,
        child: Card(
          color:
              selecting && selected
                  ? Color.alphaBlend(
                    Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: .12),
                    Theme.of(context).colorScheme.surface,
                  )
                  : null,
          shape:
              selecting && selected
                  ? RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.primary,
                      width: 1.5,
                    ),
                  )
                  : null,
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: InkWell(
            onTap:
                busy
                    ? null
                    : () =>
                        selecting
                            ? toggleSelection(b.id)
                            : context.push('/saved/${b.id}'),
            onLongPress: busy ? null : () => toggleSelection(b.id),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (selecting)
                        Checkbox(
                          value: selected,
                          checkColor: Theme.of(context).colorScheme.onPrimary,
                          semanticLabel:
                              'Select ${b.title ?? b.author ?? 'saved item'}',
                          onChanged: busy ? null : (_) => toggleSelection(b.id),
                        ),
                      Expanded(
                        child: Text(
                          '${typeLabel(b.type)}${b.domain == null ? '' : ' · ${b.domain}'}${b.isPublished ? ' · Published${b.publishedWeek == null ? '' : ' in ${b.publishedWeek}'}' : ''}',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    b.title?.isNotEmpty == true
                        ? b.title!
                        : b.contentText ?? b.contentUrl ?? 'Saved excerpt',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (b.summary?.isNotEmpty == true)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        b.summary!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  if (!selecting) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton.icon(
                          onPressed:
                              busy
                                  ? null
                                  : () => context.push('/saved/${b.id}'),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: Text(
                            b.summary?.isNotEmpty == true
                                ? 'Edit thought'
                                : 'Add thought',
                          ),
                        ),
                        IncludeThisWeekButton(bookmarkId: b.id),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> changeArchive(Iterable<int> ids, bool archived) async {
    if (busy) return;
    final keys = ids.toList();
    final repo = ref.read(bookmarkRepositoryProvider);
    setState(() => busy = true);
    try {
      final previous = await repo.archiveMany(keys, archived);
      if (!mounted) return;
      clearSelection();
      final count = previous.length;
      if (count == 0) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.removeCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${archived ? 'Archived' : 'Restored'} $count ${count == 1 ? 'item' : 'items'}',
          ),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              try {
                await repo.restoreArchiveStates(previous);
              } catch (_) {
                if (mounted) {
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Could not undo. You can change the items again in Saved or Archived.',
                      ),
                    ),
                  );
                }
              }
            },
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not update the selected items. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

String typeLabel(String type) => switch (type) {
  'photo' => 'Photo',
  'hnArticle' => 'HN article',
  'hnComment' => 'HN comment',
  'tweet' => 'Post',
  'video' => 'Video',
  _ => 'Web',
};
