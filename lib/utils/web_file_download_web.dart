// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:convert';
import 'dart:html' as html;

Future<bool> triggerWebFileDownload({
  required List<int> bytes,
  required String filename,
  String mimeType = 'image/png',
}) async {
  try {
    final base64String = base64Encode(bytes);
    final anchor = html.AnchorElement(
      href: 'data:$mimeType;base64,$base64String',
    )
      ..setAttribute('download', filename)
      ..style.display = 'none';
    html.document.body?.children.add(anchor);
    anchor.click();
    anchor.remove();
    return true;
  } catch (_) {
    return false;
  }
}

Future<bool> triggerWebUrlDownload(String url) async {
  try {
    // Same-window navigation is never blocked by iOS/iPadOS Safari popup blockers
    // after async calls. For Content-Disposition: attachment responses (CSV/PDF),
    // Safari keeps the SPA open and opens its native Download prompt.
    html.window.location.assign(url);
    return true;
  } catch (_) {
    return false;
  }
}
