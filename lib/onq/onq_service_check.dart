part of 'onq_models.dart';

enum OnqService {
  google('google', 'Google'),
  github('github', 'GitHub'),
  youtube('youtube', 'YouTube Premium 地区', 'premium_region'),
  chatgpt('chatgpt', 'ChatGPT'),
  claude('claude', 'Claude'),
  gemini('gemini', 'Gemini'),
  netflix('netflix', 'Netflix 片库', 'catalog'),
  disneyPlus('disney_plus', 'Disney+ 地区', 'region'),
  primeVideo('prime_video', 'Prime Video'),
  spotify('spotify', 'Spotify'),
  tiktok('tiktok', 'TikTok'),
  discord('discord', 'Discord'),
  bilibili('bilibili', 'Bilibili');

  const OnqService(this.code, this.label, [this.capability = 'availability']);
  final String code;
  final String label;
  final String capability;
}

enum OnqServiceStatus {
  available('available', '可用'),
  unavailable('unavailable', '不可用'),
  restricted('restricted', '受限'),
  disallowedIsp('disallowed_isp', '运营商受限'),
  blocked('blocked', '被阻止'),
  unsupportedRegion('unsupported_region', '地区不支持'),
  originalsOnly('originals_only', '仅原创内容'),
  comingSoon('coming_soon', '即将上线'),
  timeout('timeout', '超时'),
  failed('failed', '检测失败');

  const OnqServiceStatus(this.code, this.label);
  final String code;
  final String label;
}

/// Only the service result travels beyond the adapter. Neither an address
/// nor the routing chain is a field in this representation.
final class OnqServiceCheck {
  OnqServiceCheck({
    required this.service,
    required this.status,
    required DateTime checkedAt,
    String? region,
    int? delayMs,
  }) : checkedAt = checkedAt.toUtc(),
       region = region != null && RegExp(r'^[A-Z]{2}$').hasMatch(region)
           ? region
           : null,
       delayMs = delayMs != null && delayMs > 0 ? delayMs : null;

  final OnqService service;
  final OnqServiceStatus status;
  final DateTime checkedAt;
  final String? region;
  final int? delayMs;

  String get summary => [
    service.label,
    status.label,
    ?region,
    if (delayMs != null) '$delayMs ms',
  ].join(' · ');

  Map<String, Object?> toJson() => {
    'service': service.code,
    'capability': service.capability,
    'status': status.code,
    'checked_at': onqUtc(checkedAt),
    if (region != null) 'region': region,
    if (delayMs != null) 'delay_ms': delayMs,
  };

  factory OnqServiceCheck.fromJson(Map<String, Object?> json) {
    final service = OnqService.values.firstWhere(
      (s) => s.code == json['service'] && s.capability == json['capability'],
    );
    return OnqServiceCheck(
      service: service,
      status: OnqServiceStatus.values.firstWhere(
        (s) => s.code == json['status'],
      ),
      checkedAt: DateTime.parse(json['checked_at'] as String),
      delayMs: json['delay_ms'] as int?,
      region: json['region'] as String?,
    );
  }
}
