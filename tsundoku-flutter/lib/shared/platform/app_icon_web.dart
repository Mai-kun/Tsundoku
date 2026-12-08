import 'package:web/web.dart' as web;

Future<void> setAppIcon(String icon) async {
  final existing = web.document.querySelector('link[rel="icon"]');
  final link =
      (existing ?? web.document.createElement('link')) as web.HTMLLinkElement;
  link.rel = 'icon';
  link.type = 'image/png';
  link.href = icon == 'alt' ? 'icons/alt.png' : 'icons/default.png';
  if (existing == null) web.document.head?.appendChild(link);
}
