import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Writes files to a temporary folder and hands them to Android's share
/// sheet, where they can be saved to Google Drive, sent, or opened with
/// Google Calendar.
abstract final class ShareHelper {
  static Future<File> writeTemp(String fileName, String contents) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsString(contents, flush: true);
    return file;
  }

  static Future<void> shareFile({
    required String fileName,
    required String contents,
    required String mimeType,
    String? subject,
    String? text,
  }) async {
    final file = await writeTemp(fileName, contents);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType, name: fileName)],
        subject: subject,
        text: text,
      ),
    );
  }

  static Future<void> shareText(String text, {String? subject}) =>
      SharePlus.instance.share(ShareParams(text: text, subject: subject));

  static Future<bool> openUrl(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);
}
