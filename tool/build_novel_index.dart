import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:novels_world/core/models/novel.dart';
import 'package:novels_world/core/services/global_search_controller.dart';
import 'package:novels_world/extractors/novel_source.dart';
import 'package:novels_world/extractors/source_registry.dart';

/// High-priority & all-time favourite novel/classic sources that get deeper
/// popular pagination during the weekly index build.
const Set<String> _deepFavouriteSourceIds = {
  'readnovelfull',
  'novelfull',
  'novelfire',
  'royalroad',
  'scribblehub',
  'freewebnovel',
  'wuxiaworld',
  'novelbin',
  'allnovelfull',
  'libread',
  'lightnovelpub',
  'gutenberg',
  'standard_ebooks',
  'openlibrary',
  'internet_archive',
};

/// Book repositories queried explicitly for all-time bestsellers & classics.
const Set<String> _bookRepositoryIds = {
  'openlibrary',
  'internet_archive',
  'gutenberg',
  'standard_ebooks',
  'oceanofpdf',
  'vdocpub',
  'libgen',
};

/// Curated list of all-time best books, modern classics, sci-fi/fantasy epics,
/// and iconic web novels so they are always indexed with direct source URLs.
const List<String> _allTimeBestBooks = [
  'Dune',
  'Harry Potter',
  'The Hobbit',
  'The Lord of the Rings',
  'A Game of Thrones',
  '1984',
  'Brave New World',
  'Fahrenheit 451',
  'The Great Gatsby',
  'To Kill a Mockingbird',
  'The Catcher in the Rye',
  'Pride and Prejudice',
  'Frankenstein',
  'Dracula',
  'The Odyssey',
  'Crime and Punishment',
  'The Brothers Karamazov',
  'War and Peace',
  'Don Quixote',
  'The Count of Monte Cristo',
  'Les Miserables',
  'Sherlock Holmes',
  'Foundation',
  'Ender\'s Game',
  'The Hitchhiker\'s Guide to the Galaxy',
  'Project Hail Mary',
  'The Martian',
  'Mistborn',
  'The Way of Kings',
  'The Name of the Wind',
  'The Witcher',
  'The Wheel of Time',
  'Percy Jackson',
  'The Hunger Games',
  'The Alchemist',
  'The Little Prince',
  'One Hundred Years of Solitude',
  'The Picture of Dorian Gray',
  'Wuthering Heights',
  'Jane Eyre',
  'Moby Dick',
  'Alice\'s Adventures in Wonderland',
  'The Art of War',
  'Meditations',
  'Sapiens',
  'Atomic Habits',
  'The Da Vinci Code',
  'The Kite Runner',
  'Life of Pi',
  'Norwegian Wood',
  'Kafka on the Shore',
];

class _IndexedEntryBuilder {
  String title;
  final String normalizedTitle;
  String author;
  final Map<String, String> sources = {};

  _IndexedEntryBuilder({
    required this.title,
    required this.normalizedTitle,
    this.author = '',
  });

  void merge({
    required String candidateTitle,
    required String candidateAuthor,
    required String sourceId,
    required String compactUrl,
  }) {
    if (candidateTitle.length > title.length && !candidateTitle.contains('...')) {
      title = candidateTitle;
    }
    if (author.isEmpty &&
        candidateAuthor.isNotEmpty &&
        candidateAuthor.toLowerCase() != 'unknown' &&
        candidateAuthor.toLowerCase() != 'unknown author') {
      author = candidateAuthor;
    }
    sources.putIfAbsent(sourceId, () => compactUrl);
  }

  Map<String, dynamic> toJson() => {
        't': title,
        'n': normalizedTitle,
        if (author.isNotEmpty) 'a': author,
        's': sources,
      };
}

String _compactNovelUrl(String url, String baseUrl) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return trimmed;
  final cleanBase = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
  if (cleanBase.isNotEmpty && trimmed.startsWith(cleanBase)) {
    final rel = trimmed.substring(cleanBase.length);
    return rel.isEmpty ? '/' : rel;
  }
  return trimmed;
}

/// Fetches dynamic popular & all-time most-read book titles from public
/// catalog APIs (OpenLibrary Trending/Classics + Gutendex Most Downloaded),
/// merged with [_allTimeBestBooks].
Future<List<String>> _collectPopularBookTitles() async {
  final titlesByNorm = <String, String>{};

  void addTitle(String raw) {
    final clean = raw.trim();
    if (clean.length < 2) return;
    final norm = GlobalSearchController.normalizeTitle(clean);
    if (norm.length < 2) return;
    titlesByNorm.putIfAbsent(norm, () => clean);
  }

  for (final t in _allTimeBestBooks) {
    addTitle(t);
  }

  final client = http.Client();
  try {
    // 1. OpenLibrary Yearly Trending Books (modern bestsellers & most-read)
    try {
      final res = await client
          .get(Uri.parse('https://openlibrary.org/trending/yearly.json?limit=250'))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final works = data['works'] as List<dynamic>? ?? const [];
        for (final w in works) {
          if (w is Map<String, dynamic> && w['title'] is String) {
            addTitle(w['title'] as String);
          }
        }
      }
    } catch (_) {}

    // 2. OpenLibrary Classic Literature & Sci-Fi/Fantasy Subjects
    for (final subject in ['classic_literature', 'science_fiction', 'fantasy']) {
      try {
        final res = await client
            .get(Uri.parse('https://openlibrary.org/subjects/$subject.json?limit=100'))
            .timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final works = data['works'] as List<dynamic>? ?? const [];
          for (final w in works) {
            if (w is Map<String, dynamic> && w['title'] is String) {
              addTitle(w['title'] as String);
            }
          }
        }
      } catch (_) {}
    }

    // 3. Gutendex Most Downloaded Public-Domain Classics
    try {
      final res = await client
          .get(Uri.parse('https://gutendex.com/books?sort=popular'))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final results = data['results'] as List<dynamic>? ?? const [];
        for (final b in results) {
          if (b is Map<String, dynamic> && b['title'] is String) {
            addTitle(b['title'] as String);
          }
        }
      }
    } catch (_) {}
  } finally {
    client.close();
  }

  return titlesByNorm.values.take(500).toList();
}

Future<void> _crawlSource(
  NovelSource source,
  Map<String, _IndexedEntryBuilder> indexMap, {
  required int popularPages,
  required int latestPages,
  required Duration requestTimeout,
  required List<String> popularBookTitles,
}) async {
  final seenUrls = <String>{};
  final maxPop = _deepFavouriteSourceIds.contains(source.id) ? popularPages * 2 : popularPages;

  void ingest(List<Novel> novels) {
    for (final novel in novels) {
      final rawTitle = novel.title.trim();
      final rawUrl = novel.sourceUrl.trim();
      if (rawTitle.isEmpty || rawUrl.isEmpty) continue;

      final norm = GlobalSearchController.normalizeTitle(rawTitle);
      if (norm.length < 2) continue;

      final compactUrl = _compactNovelUrl(rawUrl, source.baseUrl);
      final existing = indexMap[norm];
      if (existing != null) {
        existing.merge(
          candidateTitle: rawTitle,
          candidateAuthor: novel.author.trim(),
          sourceId: source.id,
          compactUrl: compactUrl,
        );
      } else {
        final entry = _IndexedEntryBuilder(
          title: rawTitle,
          normalizedTitle: norm,
          author: (novel.author.trim().toLowerCase() == 'unknown' ||
                  novel.author.trim().toLowerCase() == 'unknown author')
              ? ''
              : novel.author.trim(),
        );
        entry.sources[source.id] = compactUrl;
        indexMap[norm] = entry;
      }
    }
  }

  Future<void> crawlFeed(
    String label,
    int pages,
    Future<List<Novel>> Function(int page) fetcher,
  ) async {
    for (int page = 1; page <= pages; page++) {
      try {
        final results = await fetcher(page).timeout(requestTimeout);
        if (results.isEmpty) break;

        var newCount = 0;
        for (final n in results) {
          if (seenUrls.add(n.sourceUrl.trim())) {
            newCount++;
          }
        }
        ingest(results);
        if (newCount == 0) break;
      } catch (_) {
        // Stop paging this feed on timeout/403/network error so other sources aren't delayed.
        break;
      }
    }
  }

  await crawlFeed('popular', maxPop, (p) => source.getPopular(page: p));
  await crawlFeed('latest', latestPages, (p) => source.getLatest(page: p));

  if (_bookRepositoryIds.contains(source.id)) {
    for (final bookTitle in popularBookTitles) {
      try {
        final results = await source.search(bookTitle, page: 1).timeout(requestTimeout);
        if (results.isNotEmpty) {
          ingest(results.take(5).toList());
        }
      } catch (_) {
        // Continue indexing remaining titles even if one query fails or times out.
      }
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  test('Build compressed multi-source novel index', () async {
    final env = Platform.environment;
    final popularPages = int.tryParse(env['INDEX_POPULAR_PAGES'] ?? '') ?? 50;
    final latestPages = int.tryParse(env['INDEX_LATEST_PAGES'] ?? '') ?? 15;
    final concurrency = int.tryParse(env['INDEX_CONCURRENCY'] ?? '') ?? 8;
    final limitSources = int.tryParse(env['INDEX_LIMIT_SOURCES'] ?? '');
    const requestTimeout = Duration(seconds: 10);

    var sources = SourceRegistry.getAllSources()
        .where((s) => s.id != 'local_epub')
        .toList();
    if (limitSources != null && limitSources > 0 && limitSources < sources.length) {
      sources = sources.take(limitSources).toList();
    }

    final popularBookTitles = await _collectPopularBookTitles();
    // ignore: avoid_print
    print('Collected ${popularBookTitles.length} popular/classic book titles for repository matching');

    final indexMap = <String, _IndexedEntryBuilder>{};
    var nextIdx = 0;
    var completed = 0;

    Future<void> worker() async {
      while (true) {
        if (nextIdx >= sources.length) return;
        final source = sources[nextIdx++];
        await _crawlSource(
          source,
          indexMap,
          popularPages: popularPages,
          latestPages: latestPages,
          requestTimeout: requestTimeout,
          popularBookTitles: popularBookTitles,
        );
        completed++;
        if (completed % 10 == 0 || completed == sources.length) {
          // ignore: avoid_print
          print('Indexed $completed/${sources.length} sources (${indexMap.length} unique titles)');
        }
      }
    }

    final workers = List.generate(
      sources.length < concurrency ? sources.length : concurrency,
      (_) => worker(),
    );
    await Future.wait(workers);

    final entries = indexMap.values.toList()
      ..sort((a, b) {
        final bySources = b.sources.length.compareTo(a.sources.length);
        if (bySources != 0) return bySources;
        return a.normalizedTitle.compareTo(b.normalizedTitle);
      });

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final payload = {
      'version': 1,
      'generatedAt': nowIso,
      'count': entries.length,
      'sourcesCrawled': sources.length,
      'novels': entries.map((e) => e.toJson()).toList(),
    };

    final buildDir = Directory('build');
    if (!await buildDir.exists()) {
      await buildDir.create(recursive: true);
    }

    final jsonBytes = utf8.encode(jsonEncode(payload));
    final gzBytes = gzip.encode(jsonBytes);

    final gzFile = File('build/novel_index.json.gz');
    await gzFile.writeAsBytes(gzBytes, flush: true);

    final metaFile = File('build/novel_index_meta.json');
    await metaFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'version': 1,
        'generatedAt': nowIso,
        'count': entries.length,
        'sourcesCrawled': sources.length,
        'rawBytes': jsonBytes.length,
        'gzipBytes': gzBytes.length,
      }),
      flush: true,
    );

    // ignore: avoid_print
    print(
      '✅ Built build/novel_index.json.gz: ${entries.length} titles from ${sources.length} sources '
      '(${(gzBytes.length / 1024).toStringAsFixed(1)} KB gzipped)',
    );
    expect(entries, isNotEmpty);
  }, timeout: const Timeout(Duration(minutes: 45)));
}
