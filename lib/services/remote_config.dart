import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// 远程配置服务 - 从 admin 后台获取最新 API 地址
class RemoteConfig {
  static RemoteConfig? _instance;
  static RemoteConfig get instance => _instance ??= RemoteConfig._();
  RemoteConfig._();

  // admin 后台配置接口地址
  static const _configApiUrl = 'https://admin-a.up.railway.app';

  // 兜底地址（远程和缓存都失败时使用）
  static const _fallbackUrls = [
    'https://a-a.up.railway.app',
  ];

  String _apiUrl = _fallbackUrls[0];
  List<String> _backupUrls = [];
  bool _cacheLoaded = false;
  String _source = 'default';

  String get apiUrl => _apiUrl;

  /// 所有可用 API 地址（主 + 备用），用于竞速连接
  List<String> get allApiUrls {
    final seen = <String>{};
    final all = <String>[];
    for (final u in [_apiUrl, ..._backupUrls]) {
      if (seen.add(u)) all.add(u);
    }
    return all;
  }

  String get source => _source;
  String get sourceLabel {
    switch (_source) {
      case 'remote':
        return '数据库';
      case 'cache':
        return '本地缓存';
      default:
        return '内置默认';
    }
  }

  String? _tryNormalizeApiUrl(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;

    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) return null;

    late final String normalized;
    if (uri.scheme == 'ws') {
      normalized = uri.replace(scheme: 'http').toString();
    } else if (uri.scheme == 'wss') {
      normalized = uri.replace(scheme: 'https').toString();
    } else {
      normalized = uri.toString();
    }

    return normalized.endsWith('/') ? normalized.substring(0, normalized.length - 1) : normalized;
  }

  /// 快速初始化：立即使用缓存/默认值，后台静默拉取远程配置
  Future<void> init({bool forceRefresh = false}) async {
    if (!_cacheLoaded) {
      final prefs = await SharedPreferences.getInstance();
      final rawCachedApiUrl = _tryNormalizeApiUrl(
        prefs.getString('remote_api_url') ?? '',
      );
      if (rawCachedApiUrl != null) {
        _apiUrl = rawCachedApiUrl;
        _source = 'cache';
      }
      final cachedBackups = prefs.getStringList('remote_api_backup_urls') ?? [];
      _backupUrls = cachedBackups.isNotEmpty ? cachedBackups : [];
      _cacheLoaded = true;
    }

    if (forceRefresh) {
      await _fetchRemoteConfig();
    } else {
      unawaited(_fetchRemoteConfig());
    }
  }

  /// 从 admin 后台获取最新 API 地址
  Future<void> _fetchRemoteConfig() async {
    if (_configApiUrl.isEmpty) return; // 未配置则跳过
    try {
      final resp = await http
          .get(
            Uri.parse('$_configApiUrl/api/config'),
          )
          .timeout(const Duration(seconds: 3));

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final remoteCurrent = _tryNormalizeApiUrl((data['api_url'] as String?) ?? '');
        final remoteBackups = <String>[];
        final rawBackups = data['backup_urls'] as List<dynamic>? ?? [];
        for (final u in rawBackups) {
          final normalized = _tryNormalizeApiUrl(u as String);
          if (normalized != null) remoteBackups.add(normalized);
        }

        if (remoteCurrent != null) {
          _apiUrl = remoteCurrent;
          _source = 'remote';
          _backupUrls = remoteBackups.isNotEmpty ? remoteBackups : [];

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('remote_api_url', _apiUrl);
          await prefs.setStringList('remote_api_backup_urls', _backupUrls);
        }
      }
    } catch (_) {
      // 远程失败时保持当前值
    }
  }

  Future<void> refresh() => init(forceRefresh: true);
}
