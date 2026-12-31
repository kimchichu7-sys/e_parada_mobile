import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/web_file_download.dart';
import 'api_client.dart';
import 'auth_service.dart';

class RecordExportService {
  static Future<String> fetchSignedDownloadUrl({
    required String type,
    String? startDate,
    String? endDate,
    int? supportRequestId,
  }) async {
    final token = await AuthService.requireToken();
    final body = <String, dynamic>{'type': type};
    if (startDate != null && startDate.isNotEmpty) {
      body['start_date'] = startDate;
    }
    if (endDate != null && endDate.isNotEmpty) {
      body['end_date'] = endDate;
    }
    if (supportRequestId != null) {
      body['support_request_id'] = supportRequestId;
    }

    final response = await ApiClient.postJson(
      'exports/signed-url',
      headers: AuthService.bearerHeaders(token),
      body: body,
    );
    ApiClient.requireStatus(response, const {200});
    final data = ApiClient.decodeObject(response);
    final url = data['url']?.toString() ?? '';
    if (url.isEmpty) {
      throw const ApiException('Unable to generate secure download link.');
    }
    return url;
  }

  static Future<void> downloadRecord({
    required String type,
    String? startDate,
    String? endDate,
    int? supportRequestId,
  }) async {
    final signedUrl = await fetchSignedDownloadUrl(
      type: type,
      startDate: startDate,
      endDate: endDate,
      supportRequestId: supportRequestId,
    );
    if (kIsWeb) {
      final opened = await openUrlOnWeb(signedUrl);
      if (opened) return;
      final fallback = await launchUrl(
        Uri.parse(signedUrl),
        webOnlyWindowName: '_self',
      );
      if (!fallback) {
        throw const ApiException('Unable to start download in your browser.');
      }
      return;
    }

    final uri = Uri.parse(signedUrl);
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched) {
      final fallback = await launchUrl(uri, mode: LaunchMode.platformDefault);
      if (!fallback) {
        throw const ApiException('Unable to open download in your browser.');
      }
    }
  }
}
