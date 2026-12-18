import 'package:flutter_test/flutter_test.dart';
import 'package:novels_world/core/models/novel.dart';
import 'package:novels_world/core/services/local_novel_index_service.dart';

void main() {
  test('LocalNovelIndexService ingests novels and returns ranked autosuggestions', () {
    final index = LocalNovelIndexService.instance;
    index.ingestNovels([
      const Novel(
        id: 'novelfire_1',
        title: 'Shadow Slave',
        author: 'Guiltythree',
        coverUrl: '',
        description: '',
        sourceUrl: 'https://novelfire.net/book/shadow-slave',
        sourceId: 'novelfire',
      ),
      const Novel(
        id: 'readnovelfull_1',
        title: 'Shadow Slave',
        author: 'Guiltythree',
        coverUrl: '',
        description: '',
        sourceUrl: 'https://readnovelfull.com/shadow-slave.html',
        sourceId: 'readnovelfull',
      ),
      const Novel(
        id: 'royalroad_1',
        title: 'The Shadow of the Monarch',
        author: 'Someone',
        coverUrl: '',
        description: '',
        sourceUrl: 'https://www.royalroad.com/fiction/12345/the-shadow-of-the-monarch',
        sourceId: 'royalroad',
      ),
    ]);

    final prefixHits = index.searchSuggestions('shadow');
    expect(prefixHits, isNotEmpty);
    expect(prefixHits.first.title, 'Shadow Slave');
    expect(prefixHits.first.sources.keys, containsAll(['novelfire', 'readnovelfull']));

    final substringHits = index.searchSuggestions('monarch');
    expect(substringHits.any((e) => e.title == 'The Shadow of the Monarch'), isTrue);

    final resolved = prefixHits.first.resolveUrl('novelfire', prefixHits.first.sources['novelfire']!);
    expect(resolved, 'https://novelfire.net/book/shadow-slave');
  });
}
