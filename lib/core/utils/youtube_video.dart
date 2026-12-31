import 'content_utils.dart';

class YouTubeVideo {
  final Uri source;
  final String id;
  final int start;
  final bool portrait;

  const YouTubeVideo._(this.source, this.id, this.start, this.portrait);

  /// The URL distinguishes a Short only when it has the explicit /shorts/
  /// path. An ordinary watch or share URL can carry either frame shape.
  static YouTubeVideo? parse(String url, {bool? portrait}) {
    final text = url.trim();
    if (text.isEmpty) return null;
    final safe = safeWebUrl(text.contains('://') ? text : 'https://$text');
    if (safe == null) return null;
    final uri = Uri.parse(safe);
    final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
    try {
      final path = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      String? id;
      var isShort = false;
      if (host == 'youtu.be' && path.length == 1) {
        id = path.first;
      } else if ([
        'youtube.com',
        'm.youtube.com',
        'youtube-nocookie.com',
      ].contains(host)) {
        if (path.length == 1 && path.first == 'watch') {
          id = uri.queryParameters['v'];
        } else if (path.length == 2 &&
            ['shorts', 'embed', 'live'].contains(path.first)) {
          id = path[1];
          isShort = path.first == 'shorts';
        }
      }
      if (id == null || !RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id)) {
        return null;
      }
      final raw =
          uri.queryParameters['start'] ??
          uri.queryParameters['t'] ??
          (uri.fragment.startsWith('t=') ? uri.fragment.substring(2) : '');
      return YouTubeVideo._(uri, id, parseStart(raw) ?? 0, portrait ?? isShort);
    } on FormatException {
      // Malformed escapes can fail while the source URL is still being typed.
      return null;
    }
  }

  static int? parseStart(String input) {
    final text = input.trim().toLowerCase();
    if (text.isEmpty) return 0;
    final clock = RegExp(
      r'^(?:(\d{1,2}):)?(\d{1,4}):([0-5]\d)$',
    ).firstMatch(text);
    final units = RegExp(
      r'^(?:(\d{1,2})h)?(?:(\d{1,4})m)?(?:(\d{1,5})s?)?$',
    ).firstMatch(text);
    final match = clock ?? units;
    if (match == null) return null;
    int part(int i) => int.tryParse(match[i] ?? '') ?? 0;
    if (clock != null && match[1] != null && part(2) >= 60) return null;
    final seconds = part(1) * 3600 + part(2) * 60 + part(3);
    return seconds <= 86400 ? seconds : null;
  }

  String get startLabel {
    String pad(int value) => value.toString().padLeft(2, '0');
    final hours = start ~/ 3600;
    return '${hours > 0 ? '$hours:' : ''}${pad(start ~/ 60 % 60)}:${pad(start % 60)}';
  }

  /// Store an edited start on the public card URL. The linked title, preview
  /// and embed all use it, leaving the original bookmark untouched.
  String withStart(int seconds) {
    final query =
        Map<String, dynamic>.of(source.queryParametersAll)
          ..remove('start')
          ..remove('t');
    if (seconds > 0) {
      if (source.path.startsWith('/embed/')) {
        query['start'] = '$seconds';
      } else {
        query['t'] = '${seconds}s';
      }
    }
    final base =
        source.fragment.startsWith('t=') ? source.removeFragment() : source;
    return base
        .replace(queryParameters: query)
        .toString()
        .replaceFirst(RegExp(r'\?(?=#|$)'), '');
  }

  String get shape => portrait ? 'portrait' : 'landscape';
  String get frameLabel => portrait ? 'Portrait · 9:16' : 'Landscape · 16:9';

  String get embedUrl =>
      'https://www.youtube-nocookie.com/embed/$id${start > 0 ? '?start=$start' : ''}';
  String get iframe {
    final frame =
        portrait
            ? 'aspect-ratio:9/16;width:100%;max-width:360px;margin:1em auto;'
            : 'aspect-ratio:16/9;width:100%;margin:1em 0;';
    return '<div class="roundup-video" data-youtube-shape="$shape" style="$frame">\n'
        '<iframe src="$embedUrl" title="YouTube video" loading="lazy" '
        'style="width:100%;height:100%;border:0;" '
        'allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share" '
        'referrerpolicy="strict-origin-when-cross-origin" allowfullscreen></iframe>\n</div>';
  }
}
