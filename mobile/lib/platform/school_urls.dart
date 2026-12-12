bool schoolUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      uri.port == 443 &&
      (uri.host == 'bucm.edu.cn' || uri.host.endsWith('.bucm.edu.cn'));
}

bool authenticationUrl(String value) {
  if (schoolUrl(value)) return true;
  final uri = Uri.tryParse(value);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      uri.port == 443 &&
      const {
        'open.weixin.qq.com',
        'work.weixin.qq.com',
        'login.work.weixin.qq.com',
        'open.work.weixin.qq.com',
      }.contains(uri.host);
}
