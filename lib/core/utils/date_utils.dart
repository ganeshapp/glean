class AppDateUtils {
  AppDateUtils._();

  static String timeAgo(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);

    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return _ago(diff.inHours, 'hour');
    if (diff.inDays < 7) {
      return diff.inDays == 1 ? 'Yesterday' : '${diff.inDays} days ago';
    }
    if (diff.inDays < 30) return _ago(diff.inDays ~/ 7, 'week');
    if (diff.inDays < 365) return _ago(diff.inDays ~/ 30, 'month');
    return _ago(diff.inDays ~/ 365, 'year');
  }

  static String _ago(int value, String unit) =>
      '$value $unit${value == 1 ? '' : 's'} ago';

  static String formatDate(DateTime dateTime) {
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${dateTime.day} ${months[dateTime.month - 1]} ${dateTime.year}';
  }
}
