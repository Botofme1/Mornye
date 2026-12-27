import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

/// Google accepts any loopback port for a "Desktop app" client.
const youtubeRedirectUri = 'http://127.0.0.1:43821';

const _storage = FlutterSecureStorage();
const _clientIdKey = 'youtube_client_id';
const _secretKey = 'youtube_client_secret';
const _refreshKey = 'youtube_refresh_token';

class YouTubePlaylist {
  const YouTubePlaylist({required this.name, required this.url, this.cover});

  final String name;
  final String url;
  final String? cover;
}

/// Null while signed out, otherwise the person's playlists.
final youtubeProvider =
    AsyncNotifierProvider<YouTubeNotifier, List<YouTubePlaylist>?>(
      YouTubeNotifier.new,
    );

class YouTubeNotifier extends AsyncNotifier<List<YouTubePlaylist>?> {
  HttpServer? _server;

  @override
  Future<List<YouTubePlaylist>?> build() async {
    ref.onDispose(() => _server?.close(force: true));
    final clientId = await _storage.read(key: _clientIdKey);
    final refresh = await _storage.read(key: _refreshKey);
    final secret = await _storage.read(key: _secretKey);
    if (clientId == null || secret == null || refresh == null) return null;
    final token = await _token({
      'grant_type': 'refresh_token',
      'refresh_token': refresh,
      'client_id': clientId,
      'client_secret': secret,
    });
    return _playlists(token);
  }

  /// Authorization Code with PKCE. A Google desktop client also has a secret,
  /// which the person enters; it is never built into the app.
  Future<void> signIn(String clientId, String secret) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final verifier = _random(64);
      final expected = _random(16);
      final challenge = base64Url
          .encode(sha256.convert(ascii.encode(verifier)).bytes)
          .replaceAll('=', '');
      await _server?.close(force: true);
      final server = _server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        43821,
      );
      try {
        final opened = await launchUrl(
          Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
            'client_id': clientId,
            'response_type': 'code',
            'redirect_uri': youtubeRedirectUri,
            'scope': 'https://www.googleapis.com/auth/youtube.readonly',
            'access_type': 'offline',
            'prompt': 'consent',
            'code_challenge_method': 'S256',
            'code_challenge': challenge,
            'state': expected,
          }),
          mode: LaunchMode.externalApplication,
        );
        if (!opened) throw const HttpException('Could not open the browser');
        final request = await server
            .firstWhere((r) => r.uri.queryParameters['state'] == expected)
            .timeout(const Duration(minutes: 3));
        final code = request.uri.queryParameters['code'];
        request.response
          ..headers.contentType = ContentType.text
          ..write(
            code == null
                ? 'Sign-in cancelled. Return to the app.'
                : 'Done. Return to the app.',
          );
        await request.response.close();
        if (code == null) return null;
        final token = await _token({
          'grant_type': 'authorization_code',
          'code': code,
          'redirect_uri': youtubeRedirectUri,
          'client_id': clientId,
          'client_secret': secret,
          'code_verifier': verifier,
        });
        await _storage.write(key: _clientIdKey, value: clientId);
        await _storage.write(key: _secretKey, value: secret);
        return _playlists(token);
      } finally {
        await server.close(force: true);
      }
    });
  }

  Future<void> signOut() async {
    await _storage.delete(key: _refreshKey);
    state = const AsyncData(null);
  }

  Future<String> _token(Map<String, String> body) async {
    final response = await http.post(
      Uri.https('oauth2.googleapis.com', '/token'),
      body: body,
    );
    if (response.statusCode != 200) {
      throw HttpException('YouTube sign-in failed (${response.statusCode})');
    }
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final refresh = json['refresh_token'] as String?;
    if (refresh != null) {
      await _storage.write(key: _refreshKey, value: refresh);
    }
    return json['access_token'] as String;
  }

  Future<List<YouTubePlaylist>> _playlists(String token) async {
    final response = await http.get(
      Uri.https('www.googleapis.com', '/youtube/v3/playlists', {
        'part': 'snippet',
        'mine': 'true',
        'maxResults': '7',
      }),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode != 200) {
      throw HttpException('YouTube refused (${response.statusCode})');
    }
    final json =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return [
      for (final item in json['items'] as List? ?? const [])
        if (item case {'id': final String id, 'snippet': final Map snippet})
          YouTubePlaylist(
            name: snippet['title'] as String,
            url: 'https://music.youtube.com/playlist?list=$id',
            cover: switch (snippet['thumbnails']) {
              {'medium': {'url': final String url}} => url,
              _ => null,
            },
          ),
    ];
  }

  String _random(int length) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
  }
}
