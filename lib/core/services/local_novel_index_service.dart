import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/novel.dart';
import '../../extractors/novel_source.dart';
import '../../extractors/source_registry.dart';
import 'global_search_controller.dart';

/// Compact entry in the local novel autocomplete index.
class LocalNovelIndexEntry {
  final String title;
  final String normalizedTitle;
  final String author;
  final Map<String, String> sources; // sourceId -> relative or full URL

  const LocalNovelIndexEntry({
    required this.title,
    required this.normalizedTitle,
    required this.author,
    required this.sources,
  });

  factory LocalNovelIndexEntry.fromJson(Map<String, dynamic> json) {
    final rawSources = json['s'] as Map<String, dynamic>? ?? const {};
    return LocalNovelIndexEntry(
      title: json['t'] as String? ?? '',
      normalizedTitle: json['n'] as String? ?? '',
      author: json['a'] as String? ?? '',
      sources: rawSources.map((k, v) => MapEntry(k, v.toString())),
    );
  }

  Map<String, dynamic> toJson() => {
        't': title,
        'n': normalizedTitle,
        if (author.isNotEmpty) 'a': author,
        's': sources,
      };

  /// Resolves a stored relative or absolute URL against [SourceRegistry].
  String resolveUrl(String sourceId, String storedPath) {
    if (storedPath.startsWith('http://') || storedPath.startsWith('https://')) {
      return storedPath;
    }
    final source = SourceRegistry.getSource(sourceId);
    if (source == null) return storedPath;
    final cleanBase = source.baseUrl.endsWith('/')
        ? source.baseUrl.substring(0, source.baseUrl.length - 1)
        : source.baseUrl;
    final cleanPath = storedPath.startsWith('/') ? storedPath : '/$storedPath';
    return '$cleanBase$cleanPath';
  }
}

/// Manages the offline-first local novel title + source mapping index for
/// instant (< 10 ms) autosuggestions without hammering remote websites.
class LocalNovelIndexService {
  LocalNovelIndexService._();
  static final LocalNovelIndexService instance = LocalNovelIndexService._();

  static const String _indexDownloadUrl =
      'https://github.com/AdityaPatra-dev/Novels-World/releases/download/novel-index-latest/novel_index.json.gz';
  static const String _lastSyncPrefKey = 'local_novel_index_last_sync_ms';
  static const Duration _syncInterval = Duration(days: 7);

  final Map<String, LocalNovelIndexEntry> _entriesByNorm = {};
  List<LocalNovelIndexEntry> _sortedEntries = [];
  bool _isInitialized = false;
  bool _isSyncing = false;

  int get entryCount => _sortedEntries.length;
  bool get isInitialized => _isInitialized;
  bool get isSyncing => _isSyncing;

  Future<File?> _getLocalIndexFile() async {
    if (kIsWeb) return null;
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/novel_index.json.gz');
  }

  /// Loads cached index from disk (if present) and triggers a background
  /// weekly refresh if stale. Safe to call multiple times.
  Future<void> initialize({List<Novel> libraryNovels = const []}) async {
    if (!_isInitialized) {
      _isInitialized = true;
      await _loadFromDisk();
    }
    if (libraryNovels.isNotEmpty) {
      ingestNovels(libraryNovels);
    }
    // Kick off non-blocking weekly background sync on native platforms.
    if (!kIsWeb) {
      syncIfNeeded();
    }
  }

  Future<void> _loadFromDisk() async {
    try {
      final file = await _getLocalIndexFile();
      if (file == null || !await file.exists()) return;
      final gzBytes = await file.readAsBytes();
      final jsonStr = utf8.decode(gzip.decode(gzBytes));
      _ingestPayloadJson(jsonStr);
    } catch (_) {
      // Corrupt or unreadable cache; next sync will refresh it cleanly.
    }
  }

  void _ingestPayloadJson(String jsonStr) {
    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map<String, dynamic>) return;
    final rawList = decoded['novels'] as List<dynamic>? ?? const [];
    for (final item in rawList) {
      if (item is! Map<String, dynamic>) continue;
      final entry = LocalNovelIndexEntry.fromJson(item);
      if (entry.normalizedTitle.length < 2 || entry.sources.isEmpty) continue;
      _mergeEntry(entry);
    }
    _rebuildSortedList();
  }

  void _mergeEntry(LocalNovelIndexEntry incoming) {
    final existing = _entriesByNorm[incoming.normalizedTitle];
    if (existing == null) {
      _entriesByNorm[incoming.normalizedTitle] = incoming;
      return;
    }
    final mergedSources = Map<String, String>.from(existing.sources)
      ..addAll(incoming.sources);
    _entriesByNorm[incoming.normalizedTitle] = LocalNovelIndexEntry(
      title: incoming.title.length > existing.title.length ? incoming.title : existing.title,
      normalizedTitle: existing.normalizedTitle,
      author: existing.author.isNotEmpty ? existing.author : incoming.author,
      sources: mergedSources,
    );
  }

  void _rebuildSortedList() {
    _sortedEntries = _entriesByNorm.values.toList()
      ..sort((a, b) {
        final byCount = b.sources.length.compareTo(a.sources.length);
        if (byCount != 0) return byCount;
        return a.normalizedTitle.compareTo(b.normalizedTitle);
      });
  }

  /// Passively ingests novels discovered from Library, Browse, or Search
  /// so the local autocomplete index stays fresh at zero network cost.
  void ingestNovels(Iterable<Novel> novels) {
    if (novels.isEmpty) return;
    var changed = false;
    for (final novel in novels) {
      final title = novel.title.trim();
      final url = novel.sourceUrl.trim();
      if (title.isEmpty || url.isEmpty || novel.sourceId == 'local_epub') continue;

      final norm = GlobalSearchController.normalizeTitle(title);
      if (norm.length < 2) continue;

      final source = SourceRegistry.getSource(novel.sourceId);
      var compactUrl = url;
      if (source != null) {
        final base = source.baseUrl.endsWith('/')
            ? source.baseUrl.substring(0, source.baseUrl.length - 1)
            : source.baseUrl;
        if (base.isNotEmpty && url.startsWith(base)) {
          compactUrl = url.substring(base.length);
          if (compactUrl.isEmpty) compactUrl = '/';
        }
      }

      _mergeEntry(
        LocalNovelIndexEntry(
          title: title,
          normalizedTitle: norm,
          author: novel.author.trim(),
          sources: {novel.sourceId: compactUrl},
        ),
      );
      changed = true;
    }
    if (changed) {
      _rebuildSortedList();
    }
  }

  /// Downloads the weekly pre-built index in the background if > 7 days old.
  Future<bool> syncIfNeeded({bool force = false}) async {
    if (kIsWeb || _isSyncing) return false;
    _isSyncing = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastMs = prefs.getInt(_lastSyncPrefKey) ?? 0;
      final elapsed = DateTime.now().millisecondsSinceEpoch - lastMs;
      if (!force && lastMs > 0 && elapsed < _syncInterval.inMilliseconds) {
        return false;
      }

      final response = await http
          .get(
            Uri.parse(_indexDownloadUrl),
            headers: {'User-Agent': 'Novels-World-App/1.0'},
          )
          .timeout(const Duration(seconds: 25));

      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        return false;
      }

      // Validate gzipped JSON before persisting.
      final jsonStr = utf8.decode(gzip.decode(response.bodyBytes));
      _ingestPayloadJson(jsonStr);

      final file = await _getLocalIndexFile();
      if (file != null) {
        await file.writeAsBytes(response.bodyBytes, flush: true);
      }
      await prefs.setInt(_lastSyncPrefKey, DateTime.now().millisecondsSinceEpoch);
      return true;
    } catch (_) {
      return false;
    } finally {
      _isSyncing = false;
    }
  }

  /// Returns top matching autosuggestions in < 10 ms from memory.
  List<LocalNovelIndexEntry> searchSuggestions(String query, {int limit = 8}) {
    final normQuery = GlobalSearchController.normalizeTitle(query);
    if (normQuery.length < 2 || _sortedEntries.isEmpty) return const [];

    final tokens = normQuery.split(' ').where((t) => t.isNotEmpty).toList();
    final scored = <(LocalNovelIndexEntry entry, int score)>[];

    for (final entry in _sortedEntries) {
      final n = entry.normalizedTitle;
      int score = 0;

      if (n == normQuery) {
        score = 10000;
      } else if (n.startsWith(normQuery)) {
        score = 5000 + (entry.sources.length * 10);
      } else if (n.contains(normQuery)) {
        score = 2500 + (entry.sources.length * 10);
      } else if (tokens.length > 1 && tokens.every((t) => n.contains(t))) {
        score = 1200 + (entry.sources.length * 10);
      } else {
        continue;
      }

      scored.add((entry, score));
    }

    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return scored.take(limit).map((e) => e.$1).toList();
  }

  /// Resolves [NovelSource] objects for a suggestion's source IDs.
  List<NovelSource> resolveSources(LocalNovelIndexEntry entry) {
    final list = <NovelSource>[];
    for (final id in entry.sources.keys) {
      final src = SourceRegistry.getSource(id);
      if (src != null) list.add(src);
    }
    return list;
  }
}
