import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'onq_github_config.dart';

final class OnqGithubDeviceAuthorization {
  const OnqGithubDeviceAuthorization({
    required this.userCode,
    required this.verificationUri,
    required this.interval,
    required this.expiresIn,
  });

  final String userCode;
  final Uri verificationUri;
  final Duration interval;
  final Duration expiresIn;
}

final class OnqGithubIssue {
  const OnqGithubIssue({required this.number, required this.htmlUrl});

  final int number;
  final Uri htmlUrl;
}

final class OnqGithubError implements Exception {
  const OnqGithubError(this.message);

  final String message;

  @override
  String toString() => message;
}

final class OnqGithubSubmissionUnknown implements Exception {
  const OnqGithubSubmissionUnknown();

  @override
  String toString() => 'GitHub 没有返回明确结果，请先检查仓库中的最近 Issue。';
}

final class OnqGithubTokenStore {
  OnqGithubTokenStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'onq.github.oauth.token';
  final FlutterSecureStorage _storage;

  // A local build may lack Keychain entitlements. Never fall back to a file.
  Future<T?> _tryStorage<T>(Future<T> Function() operation) async {
    try {
      return await operation();
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<String?> read() =>
      _tryStorage<String?>(() => _storage.read(key: _key));

  Future<void> write(String token) =>
      _tryStorage(() => _storage.write(key: _key, value: token));

  Future<bool> forget() async =>
      await _tryStorage(() async {
        await _storage.delete(key: _key);
        return true;
      }) ??
      false;

  Future<void> clear() => _tryStorage(() => _storage.delete(key: _key));
}

/// Direct GitHub access. No ONQ or HuaRunWin server is involved.
final class OnqGithubClient {
  OnqGithubClient({
    String? clientId,
    String? repositoryId,
    Dio? dio,
    OnqGithubTokenStore? tokenStore,
  }) : clientId =
           clientId ??
           const String.fromEnvironment(
             'ONQ_GITHUB_CLIENT_ID',
             defaultValue: onqGithubClientId,
           ),
       repositoryId =
           repositoryId ??
           const String.fromEnvironment(
             'ONQ_GITHUB_REPOSITORY_ID',
             defaultValue: onqGithubRepositoryId,
           ),
       _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 30),
               sendTimeout: const Duration(seconds: 15),
               followRedirects: false,
             ),
           ),
       _tokens = tokenStore ?? OnqGithubTokenStore();

  static const repository = 'huarunwin/open-network-quality';
  static const _api = 'https://api.github.com';
  static const _oauth = 'https://github.com';
  static const _deviceCodePath = '/login/device/code';
  static const _accessTokenPath = '/login/oauth/access_token';
  static const _issuesPath = '/repos/$repository/issues';

  final String clientId;
  final String repositoryId;
  final Dio _dio;
  final OnqGithubTokenStore _tokens;

  bool get configured =>
      clientId.trim().isNotEmpty && repositoryId.trim().isNotEmpty;

  Future<OnqGithubDeviceAuthorization> requestDeviceAuthorization() async {
    _checkConfigured();
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '$_oauth$_deviceCodePath',
        data: {'client_id': clientId},
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: const {'Accept': 'application/json'},
        ),
      );
      final data = response.data ?? const <String, dynamic>{};
      final userCode = data['user_code'] as String?;
      final deviceCode = data['device_code'] as String?;
      final verification = Uri.tryParse(
        data['verification_uri'] as String? ?? '',
      );
      if (userCode == null ||
          userCode.isEmpty ||
          deviceCode == null ||
          deviceCode.isEmpty ||
          verification == null ||
          verification.toString() != '$_oauth/login/device') {
        throw const OnqGithubError('GitHub 授权响应不完整。');
      }
      _pendingDeviceCode = deviceCode;
      return OnqGithubDeviceAuthorization(
        userCode: userCode,
        verificationUri: verification,
        interval: Duration(seconds: (data['interval'] as num?)?.toInt() ?? 5),
        expiresIn: Duration(
          seconds: (data['expires_in'] as num?)?.toInt() ?? 900,
        ),
      );
    } on DioException catch (error) {
      throw OnqGithubError(_messageFromError(error, '无法向 GitHub 请求授权。'));
    }
  }

  String? _pendingDeviceCode;

  Future<String> waitForAccessToken(
    OnqGithubDeviceAuthorization authorization,
  ) async {
    final deviceCode = _pendingDeviceCode;
    if (deviceCode == null) throw const OnqGithubError('授权流程已失效，请重新开始。');
    final deadline = DateTime.now().add(authorization.expiresIn);
    var interval = authorization.interval;
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(interval);
      try {
        final response = await _dio.post<Map<String, dynamic>>(
          '$_oauth$_accessTokenPath',
          data: {
            'client_id': clientId,
            'device_code': deviceCode,
            'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
            'repository_id': repositoryId,
          },
          options: Options(
            contentType: Headers.formUrlEncodedContentType,
            headers: const {'Accept': 'application/json'},
          ),
        );
        final data = response.data ?? const <String, dynamic>{};
        final token = data['access_token'] as String?;
        if (token != null && token.isNotEmpty) {
          _pendingDeviceCode = null;
          await _tokens.write(token);
          return token;
        }
        switch (data['error']) {
          case 'authorization_pending':
            continue;
          case 'slow_down':
            interval += const Duration(seconds: 5);
            continue;
          case 'access_denied':
            throw const OnqGithubError('你取消了 GitHub 授权。');
          case 'expired_token':
            throw const OnqGithubError('GitHub 授权码已过期，请重新开始。');
          default:
            throw OnqGithubError(
              data['error_description'] as String? ?? 'GitHub 授权失败。',
            );
        }
      } on DioException catch (error) {
        throw OnqGithubError(_messageFromError(error, '无法读取 GitHub 授权状态。'));
      }
    }
    throw const OnqGithubError('GitHub 授权等待超时，请重新开始。');
  }

  Future<String> ensureToken({
    required Future<void> Function(OnqGithubDeviceAuthorization authorization)
    onAuthorizationRequired,
  }) async {
    _checkConfigured();
    final existing = await _tokens.read();
    if (existing != null && existing.isNotEmpty) return existing;
    final authorization = await requestDeviceAuthorization();
    try {
      await onAuthorizationRequired(authorization);
      return await waitForAccessToken(authorization);
    } finally {
      _pendingDeviceCode = null;
    }
  }

  Future<String> account(String token) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '$_api/user',
        options: Options(headers: _headers(token)),
      );
      final login = response.data?['login'];
      if (response.statusCode != 200 ||
          login is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{1,100}$').hasMatch(login)) {
        throw const OnqGithubError('无法确认 GitHub 账号。');
      }
      return login;
    } on DioException catch (error) {
      if (error.response?.statusCode == 401) {
        await _tokens.clear();
        throw const OnqGithubError('GitHub 授权已失效，请重新授权。');
      }
      throw const OnqGithubError('无法确认 GitHub 账号，未提交数据。');
    }
  }

  Future<OnqGithubIssue> createIssue({
    required String title,
    required String body,
    required String token,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '$_api$_issuesPath',
        data: {'title': title, 'body': body},
        options: Options(headers: _headers(token)),
      );
      final data = response.data ?? const <String, dynamic>{};
      final number = data['number'];
      if (response.statusCode != 201 ||
          number is! int ||
          number < 1 ||
          data['html_url'] != '$_oauth/$repository/issues/$number') {
        throw const OnqGithubSubmissionUnknown();
      }
      return OnqGithubIssue(
        number: number,
        htmlUrl: Uri.parse('$_oauth/$repository/issues/$number'),
      );
    } on DioException catch (error) {
      if (error.response == null ||
          (error.response?.statusCode ?? 500) >= 500) {
        throw const OnqGithubSubmissionUnknown();
      }
      if (error.response?.statusCode == 401) {
        await _tokens.clear();
        throw const OnqGithubError('GitHub 授权已失效，请重新授权。');
      }
      throw OnqGithubError(_messageFromError(error, 'GitHub Issue 创建失败。'));
    }
  }

  Map<String, String> _headers(String token) => {
    'Accept': 'application/vnd.github+json',
    'Authorization': 'Bearer $token',
    'X-GitHub-Api-Version': '2022-11-28',
  };

  void _checkConfigured() {
    if (!configured) {
      throw const OnqGithubError(
        '客户端尚未配置 GitHub App。构建时请同时提供 ONQ_GITHUB_CLIENT_ID 和 ONQ_GITHUB_REPOSITORY_ID。',
      );
    }
  }

  static String _messageFromError(DioException error, String fallback) {
    final data = error.response?.data;
    if (data is Map && data['message'] is String) {
      return data['message'] as String;
    }
    if (data is Map && data['error_description'] is String) {
      return data['error_description'] as String;
    }
    return fallback;
  }
}
