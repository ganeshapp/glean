import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/utils/youtube_video.dart';

/// The editor shows the published frame size without loading a remote player
/// or thumbnail. Opening YouTube remains an explicit action.
class VideoSettings extends StatelessWidget {
  const VideoSettings({
    super.key,
    required this.video,
    required this.portrait,
    required this.onShape,
    required this.onStart,
  });

  final YouTubeVideo video;
  final bool? portrait;
  final ValueChanged<bool?> onShape;
  final ValueChanged<int> onStart;

  Future<void> _editStart(BuildContext context) async {
    final form = GlobalKey<FormState>();
    var input = video.startLabel;
    final seconds = await showDialog<int>(
      context: context,
      builder: (context) {
        void save() {
          if (form.currentState!.validate()) {
            Navigator.pop(context, YouTubeVideo.parseStart(input)!);
          }
        }

        return AlertDialog(
          title: const Text('Start at'),
          scrollable: true,
          content: Form(
            key: form,
            child: TextFormField(
              initialValue: input,
              autofocus: true,
              keyboardType: TextInputType.datetime,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                helperText: 'Minutes and seconds or total seconds',
                helperMaxLines: 2,
                hintText: '1:30 or 90',
              ),
              onChanged: (value) => input = value,
              validator:
                  (value) =>
                      YouTubeVideo.parseStart(value ?? '') == null
                          ? 'Use a time such as 1:30'
                          : null,
              onFieldSubmitted: (_) => save(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: save, child: const Text('Apply')),
          ],
        );
      },
    );
    if (context.mounted && seconds != null && seconds != video.start) {
      onStart(seconds);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 96,
                  height: 96,
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: video.portrait ? 9 / 16 : 16 / 9,
                      child: Material(
                        color: colors.primary.withValues(alpha: 0.08),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: BorderSide(
                            color: colors.primary.withValues(alpha: 0.65),
                          ),
                        ),
                        child: IconButton(
                          tooltip: 'Play on YouTube',
                          icon: Icon(
                            Icons.play_arrow_rounded,
                            color: colors.primary,
                          ),
                          onPressed:
                              () => launchUrl(
                                video.source,
                                mode: LaunchMode.externalApplication,
                              ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('YouTube', style: theme.textTheme.titleMedium),
                      Text(video.frameLabel, style: theme.textTheme.bodySmall),
                      TextButton(
                        onPressed: () => _editStart(context),
                        child: Text('Start at ${video.startLabel}'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final (label, value) in const [
                  ('Auto', null),
                  ('Landscape', false),
                  ('Portrait', true),
                ])
                  ChoiceChip(
                    label: Text(label),
                    showCheckmark: false,
                    selected: portrait == value,
                    onSelected: (_) => onShape(value),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
