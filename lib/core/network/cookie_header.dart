import 'dart:io';

/// 把一组 cookie 拼成 `name=value; name2=value2` 形式的 Cookie 请求头。
///
/// 为什么不能直接 `cookies.map(...).join('; ')`：
/// cookie_jar 的 `loadForRequest` 会**先输出 host 桶（www.52pojie.cn），
/// 再输出 domain 桶（.52pojie.cn）**，且同名 cookie 不去重。浏览器同一个
/// 名字只会留一个，但 jar 里两份都存在时请求头就会出现
/// `htVC_2132_saltkey=OLD; ...; htVC_2132_saltkey=NEW`。
///
/// Discuz 用 PHP 的 `$_COOKIE` 读 cookie，**同名只取第一个**。先出现的
/// host 桶 saltkey 往往是旧的（WebView 登录后 auth 是按 domain 桶里的
/// saltkey 加密的），于是 auth 解不开，站点就判成游客 —— 表现就是
/// 「已拿到凭据但站点未确认登录」。
///
/// 规则：同名只保留一个，**靠后的胜出**（domain 桶在 host 桶之后，
/// 也就是以域 cookie 为准），并保持首次出现的顺序，方便排查。
String buildCookieHeader(Iterable<Cookie> cookies) {
  final order = <String>[];
  final values = <String, String>{};
  for (final cookie in cookies) {
    if (cookie.value.isEmpty) continue;
    if (!values.containsKey(cookie.name)) {
      order.add(cookie.name);
    }
    values[cookie.name] = cookie.value;
  }
  return order.map((name) => '$name=${values[name]}').join('; ');
}

/// 同一份 Cookie 头内部也可能有重名项（WebView 原样回传时就会这样），
/// 按同样的「靠后胜出」规则摊平成 `名字 -> 值`，顺序保持首次出现。
Map<String, String> foldCookieHeader(String header) {
  final result = <String, String>{};
  for (final raw in header.split(';')) {
    final part = raw.trim();
    if (part.isEmpty) continue;
    final index = part.indexOf('=');
    if (index <= 0) continue;
    final name = part.substring(0, index).trim();
    final value = part.substring(index + 1).trim();
    if (name.isEmpty || value.isEmpty) continue;
    result[name] = value;
  }
  return result;
}
