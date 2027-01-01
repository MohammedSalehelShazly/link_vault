/// Security helpers for validating external URLs and sanitizing file identifiers.
class SecurityUtils {
  SecurityUtils._();

  static final RegExp _unsafeFileChars = RegExp(r'[^a-zA-Z0-9_-]');

  /// Returns true only for valid `http` or `https` URLs with a non-empty host.
  /// Blocks dangerous schemes such as `javascript:`, `data:`, `file:`, `vbscript:`.
  static bool isSafeHttpUri(Uri? uri) {
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return false;
    return uri.host.trim().isNotEmpty;
  }

  /// Parses [rawUrl] and returns a [Uri] only if it uses `http` or `https`
  /// with a non-empty host; otherwise returns `null`.
  static Uri? tryParseSafeHttpUri(String? rawUrl) {
    if (rawUrl == null) return null;
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    return isSafeHttpUri(uri) ? uri : null;
  }

  /// Sanitizes an arbitrary identifier (such as a link ID from an imported JSON
  /// backup) so it can never introduce path traversal sequences when used in a
  /// filename.
  static String sanitizeFileToken(String raw, {String fallback = 'item'}) {
    final cleaned = raw.replaceAll(_unsafeFileChars, '');
    if (cleaned.isEmpty) return fallback;
    return cleaned.length > 64 ? cleaned.substring(0, 64) : cleaned;
  }
}
