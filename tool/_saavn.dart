import 'dart:convert';
import 'dart:io';
void main() async {
  final c = HttpClient();
  Future<String> get(Uri u) async { final r = await (await c.getUrl(u)).close(); return r.transform(utf8.decoder).join(); }
  final enc = 'ID2ieOjCrwfgWvL5sXl4B1ImC5QfbsDyLAQrNKr343ziS9Alz8qm1xe2OJvPTtbAEnIWzuLsYZKrWBeB3SPYfhw7tS9a8Gtq';
  final body = await get(Uri.https('www.jiosaavn.com', '/api.php', {'__call':'song.generateAuthToken','url':enc,'bitrate':'320','api_version':'4','_format':'json','ctx':'web6dot0','_marker':'0'}));
  print('BODY '+body);
  final url = jsonDecode(body)['auth_url'];
  final req = await c.getUrl(Uri.parse(url)); req.headers.set('User-Agent','Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/130 Safari/537.36'); final res = await req.close();
  var n = 0; await for (final b in res) { n += b.length; }
  print('full GET ${res.statusCode} bytes=$n type=${res.headers.contentType}');
  final r2 = await c.getUrl(Uri.parse(url)); r2.headers.set('Range','bytes=5000000-5000999'); final s2 = await r2.close(); await s2.drain();
  print('range late: ${s2.statusCode}');
  exit(0);
}
