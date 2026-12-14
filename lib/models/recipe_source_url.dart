bool validRecipeUrl(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      (uri.scheme != 'https' && uri.scheme != 'http') ||
      !uri.hasAuthority ||
      uri.userInfo.isNotEmpty ||
      uri.authority.contains('@') ||
      (uri.hasPort && uri.port != (uri.scheme == 'https' ? 443 : 80)) ||
      value.length > 2048) {
    return false;
  }
  final host = uri.host.toLowerCase();
  return RegExp(r'^[a-z0-9-]+(?:\.[a-z0-9-]+)*\.[a-z]{2,63}$').hasMatch(host) &&
      !const ['.local', '.localhost', '.internal', '.home.arpa'].any(host.endsWith);
}

bool validRecipeHttpsUrl(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null || uri.scheme != 'https') return false;
  if (uri.hasPort && uri.port != 443) return false;
  return validRecipeUrl(value);
}
