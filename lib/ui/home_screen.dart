import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/services/local_novel_index_service.dart';
import '../data/download_service.dart';
import '../providers/library_provider.dart';
import 'library/library_screen.dart';
import 'browse/browse_screen.dart';
import 'downloads/downloads_screen.dart';
import 'profile/profile_screen.dart';
import 'settings/settings_screen.dart';
import 'widgets/audiobook_mini_player.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0; // Default to Browse as the first tab of the application

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final libraryNovels = context.read<LibraryProvider>().novels;
      LocalNovelIndexService.instance.initialize(libraryNovels: libraryNovels);
    });
  }

  @override
  Widget build(BuildContext context) {
    final downloadService = context.watch<DownloadService>();

    final List<Widget> pages = [
      const BrowseScreen(),
      LibraryScreen(onBrowseTap: () => setState(() => _currentIndex = 0)),
      if (!kIsWeb) DownloadsScreen(onBrowseTap: () => setState(() => _currentIndex = 0)),
      const ProfileScreen(),
      const SettingsScreen(),
    ];

    final safeIndex = _currentIndex.clamp(0, pages.length - 1);

    return Scaffold(
      body: IndexedStack(
        index: safeIndex,
        children: pages,
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AudiobookMiniPlayer(),
          NavigationBar(
            selectedIndex: safeIndex,
            onDestinationSelected: (index) => setState(() => _currentIndex = index),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.explore_outlined),
                selectedIcon: Icon(Icons.explore),
                label: 'Browse',
              ),
              const NavigationDestination(
                icon: Icon(Icons.bookmark_outline),
                selectedIcon: Icon(Icons.bookmark),
                label: 'Library',
              ),
              if (!kIsWeb)
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: downloadService.isProcessing || downloadService.queue.isNotEmpty,
                    label: Text(
                      '${downloadService.activeQueueCount}',
                      style: const TextStyle(fontSize: 10),
                    ),
                    child: const Icon(Icons.download_outlined),
                  ),
                  selectedIcon: Badge(
                    isLabelVisible: downloadService.isProcessing || downloadService.queue.isNotEmpty,
                    label: Text(
                      '${downloadService.activeQueueCount}',
                      style: const TextStyle(fontSize: 10),
                    ),
                    child: const Icon(Icons.download),
                  ),
                  label: 'Downloads',
                ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Profile',
              ),
              const NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: 'Settings',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

