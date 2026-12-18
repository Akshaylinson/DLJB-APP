import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

typedef Json = Map<String, dynamic>;

class SyncError implements Exception {
  const SyncError(this.message);
  final String message;
  @override
  String toString() => message;
}

class SheetsClient {
  static const _vault = FlutterSecureStorage();
  static final endpoint = RegExp(
    r'^https://script\.google\.com/macros/s/[\w-]+/exec$',
  );

  Future<void> store(String id, String key) async {
    await _vault.write(key: id, value: key);
    if (await _vault.read(key: id) != key) {
      throw const SyncError('Unlock device credential storage and try again.');
    }
  }

  Future<void> forget(String id) => _vault.delete(key: id);

  Future<Json> send(Json config, Json payload) async {
    final url = config['url'] as String;
    if (!endpoint.hasMatch(url)) {
      throw const SyncError('Use the Google Apps Script /exec URL.');
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final key = await _vault.read(key: config['secret_id']);
      if (key == null) {
        throw const SyncError('Re-enter the connection key in Settings.');
      }
      final body = jsonEncode({
        ...payload,
        'version': 1,
        'key': key,
        'book': config['book'],
      });
      final data = await _post(
        client,
        Uri.parse(url),
        body,
      ).timeout(const Duration(seconds: 35));
      if (data['error'] is String) throw SyncError(data['error']);
      if (data['version'] != 1 ||
          data['book'] is! String ||
          (config['book'] != null && config['book'] != data['book'])) {
        throw const SyncError('Wrong spreadsheet or incompatible deployment.');
      }
      return data;
    } on SyncError {
      rethrow;
    } on FormatException {
      throw const SyncError(
        'Check deployment access and the /exec URL. Refresh before retrying.',
      );
    } catch (_) {
      throw const SyncError(
        'Could not confirm sync. Check the network and device key storage. Refresh before retrying.',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<Json> _post(HttpClient client, Uri url, String body) async {
    final post = await client.postUrl(url);
    post.followRedirects = false;
    post.headers.contentType = ContentType.json;
    final bytes = utf8.encode(body);
    post.contentLength = bytes.length;
    post.add(bytes);
    var response = await post.close();
    // ContentService returns a one-time redirect. Never forward the POST or key.
    if (response.statusCode == 302 || response.statusCode == 303) {
      final location = Uri.parse(response.headers.value('location') ?? '');
      await response.drain<void>();
      if (location.scheme != 'https' ||
          location.host != 'script.googleusercontent.com') {
        throw const SyncError('Check Apps Script deployment access.');
      }
      final get = await client.getUrl(location);
      get.followRedirects = false;
      response = await get.close();
    }
    if (response.statusCode != 200) {
      throw const SyncError(
        'Sheets did not confirm the request. Refresh before retrying.',
      );
    }
    return jsonDecode(await utf8.decoder.bind(response).join()) as Json;
  }
}
