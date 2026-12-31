import 'school_urls.dart';

const _classroomMediaNodes = {
  'qxkt1.bucm.edu.cn',
  'qxkt2.bucm.edu.cn',
  'qxkt3.bucm.edu.cn',
  'qxkt4.bucm.edu.cn',
};

final _httpsAuthority = RegExp(r'^https://([^/?#]+)', caseSensitive: false);

/// Main documents stay on the existing school/explicit authentication boundary.
/// HTTPS media on the observed school nodes is a subresource, not a login target.
bool classroomNavigation(String value) => authenticationUrl(value);

bool classroomMedia(String value) {
  if (value.contains('#')) return false;
  final uri = Uri.tryParse(value);
  if (uri == null || uri.scheme != 'https' || uri.userInfo.isNotEmpty) {
    return false;
  }
  final authority = _httpsAuthority.firstMatch(value)?.group(1)?.toLowerCase();
  if (authority == null || authority.contains('@')) return false;
  return (_classroomMediaNodes.contains(uri.host) &&
          uri.port == 8880 &&
          authority == '${uri.host}:8880') ||
      (uri.host == 'qhz.bucm.edu.cn' &&
          uri.port == 443 &&
          (authority == uri.host || authority == '${uri.host}:443'));
}
