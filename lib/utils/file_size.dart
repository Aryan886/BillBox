/// [bytes] for people: "820 KB", "4.2 MB". Counts 1 KB as 1000 bytes, like
/// Android's own file sizes, so the number matches what the Files app shows.
String formatFileSize(int bytes) {
  if (bytes >= 1000 * 1000) {
    return '${(bytes / (1000 * 1000)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1000) return '${(bytes / 1000).round()} KB';
  return '$bytes B';
}
