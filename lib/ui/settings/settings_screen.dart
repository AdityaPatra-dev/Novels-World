import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/reader_settings.dart';
import '../../core/services/auth_service.dart';
import '../../data/storage_service.dart';
import '../../providers/settings_provider.dart';
import '../../core/services/app_update_service.dart';
import '../profile/profile_screen.dart';
import '../widgets/update_dialog.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  double _cacheSizeMb = 0.0;
  int _cachedChapters = 0;
  bool _isLoadingCache = true;

  @override
  void initState() {
    super.initState();
    _loadCacheInfo();
  }

  Future<void> _loadCacheInfo() async {
    final storage = StorageService();
    await storage.init();
    final size = await storage.getCacheSizeMb();
    final count = await storage.getTotalCachedChapterCount();
    if (mounted) {
      setState(() {
        _cacheSizeMb = size;
        _cachedChapters = count;
        _isLoadingCache = false;
      });
    }
  }

  Future<void> _clearCache() async {
    final storage = StorageService();
    await storage.init();
    await storage.clearAllChapterCache();
    await _loadCacheInfo();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Offline chapter cache cleared.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final settings = settingsProvider.settings;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (!kIsWeb)
            IconButton(
              icon: const Icon(Icons.system_update_rounded, color: Color(0xFFA78BFA)),
              tooltip: 'Check for Updates',
              onPressed: () => showAppUpdateDialog(context),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        children: [
          // Account & Cloud Sync Tile
          _buildAccountTile(context),
          const SizedBox(height: 20),

          // Section 1: Neural TTS Engine
          _buildSectionHeader('Neural Text-To-Speech'),
          Card(
            color: const Color(0xFF181822),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Active TTS Engine', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: kIsWeb ? 'system' : settings.ttsEngine,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: const Color(0xFF1E1E28),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    dropdownColor: const Color(0xFF1E1E28),
                    items: kIsWeb
                        ? const [
                            DropdownMenuItem(
                              value: 'system',
                              child: Text('Browser Speech API (Native Web Voices)'),
                            ),
                          ]
                        : const [
                            DropdownMenuItem(
                              value: 'edge_neural',
                              child: Text('Microsoft Neural HD (Studio AI)'),
                            ),
                            DropdownMenuItem(
                              value: 'kokoro',
                              child: Text('Kokoro-82M (Expressive Storyteller)'),
                            ),
                            DropdownMenuItem(
                              value: 'piper',
                              child: Text('Piper Fast (Ultra-Fast VITS)'),
                            ),
                            DropdownMenuItem(
                              value: 'sherpa',
                              child: Text('Sherpa-Matcha (CJK Specialist)'),
                            ),
                            DropdownMenuItem(
                              value: 'system',
                              child: Text('Device Native (Offline Hardware)'),
                            ),
                          ],
                    onChanged: (val) {
                      if (!kIsWeb && val != null) {
                        String defaultVoice = 'en-US-ChristopherNeural';
                        if (val == 'kokoro') defaultVoice = 'af_bella';
                        if (val == 'piper') defaultVoice = 'en_US-lessac-high';
                        if (val == 'sherpa') defaultVoice = 'cjk_storyteller_bilingual';
                        if (val == 'system') defaultVoice = 'default';
                        settingsProvider.updateTtsVoice(val, defaultVoice);
                      }
                    },
                  ),
                  const SizedBox(height: 16),

                  // Reading Speed
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Default Reading Speed', style: TextStyle(fontSize: 13)),
                      Text('${settings.ttsSpeed.toStringAsFixed(2)}x', style: const TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  Slider(
                    value: settings.ttsSpeed,
                    min: 0.5,
                    max: 2.5,
                    divisions: 8,
                    activeColor: const Color(0xFF8B5CF6),
                    onChanged: (val) => settingsProvider.updateTtsSpeed(val),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Section 2: Reader Defaults
          _buildSectionHeader('Default Typography & Theme'),
          Card(
            color: const Color(0xFF181822),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.palette_outlined, color: Color(0xFF8B5CF6)),
                  title: const Text('Default Theme'),
                  subtitle: Text(settings.theme.name.toUpperCase()),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () {
                    final next = ReaderTheme.values[(settings.theme.index + 1) % ReaderTheme.values.length];
                    settingsProvider.updateTheme(next);
                  },
                ),
                const Divider(height: 1, color: Colors.white12),
                ListTile(
                  leading: const Icon(Icons.font_download_outlined, color: Color(0xFF8B5CF6)),
                  title: const Text('Font Family'),
                  subtitle: Text(settings.fontFamily),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () {
                    const fonts = ['Lora', 'Merriweather', 'Roboto', 'Inter'];
                    final idx = fonts.indexOf(settings.fontFamily);
                    final next = fonts[(idx + 1) % fonts.length];
                    settingsProvider.updateFontFamily(next);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Section 3: Offline Storage & Cache (Mobile Only)
          if (!kIsWeb) ...[
            _buildSectionHeader('Offline Storage & Chapter Cache'),
            Card(
              color: const Color(0xFF181822),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Cached Offline Chapters', style: TextStyle(fontSize: 14)),
                        Text(
                          _isLoadingCache ? '...' : '$_cachedChapters chapters',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Storage Space Used', style: TextStyle(fontSize: 14)),
                        Text(
                          _isLoadingCache ? '...' : '${_cacheSizeMb.toStringAsFixed(2)} MB',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF8B5CF6), fontSize: 14),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _cachedChapters > 0 ? _clearCache : null,
                      icon: const Icon(Icons.delete_sweep_outlined, color: Colors.redAccent),
                      label: const Text('Clear All Chapter Cache', style: TextStyle(color: Colors.redAccent)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.redAccent),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Section 4: App Information
          _buildSectionHeader('About Novels-World'),
          Card(
            color: const Color(0xFF181822),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      FutureBuilder<String>(
                        future: AppUpdateService.getCurrentVersion(),
                        initialData: AppUpdateService.currentVersion,
                        builder: (context, snapshot) {
                          final ver = snapshot.data ?? AppUpdateService.currentVersion;
                          return Text(
                            'Novels-World v$ver',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          );
                        },
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF8B5CF6).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF8B5CF6)),
                        ),
                        child: const Text('Latest', style: TextStyle(color: Color(0xFFA78BFA), fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'High-performance offline-first novel reader with Universal Madara extractor, 5 neural TTS engines, and batch chapter downloader.',
                    style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.4),
                  ),
                  if (!kIsWeb) ...[
                    const Divider(color: Colors.white10, height: 24),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.system_update_rounded, color: Color(0xFF8B5CF6), size: 20),
                      ),
                      title: const Text('Check for Updates', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      subtitle: const Text('Check GitHub Releases for new updates', style: TextStyle(fontSize: 12, color: Colors.white54)),
                      trailing: OutlinedButton(
                        onPressed: () => showAppUpdateDialog(context),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFF8B5CF6)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        ),
                        child: const Text('Check', style: TextStyle(color: Color(0xFFA78BFA), fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountTile(BuildContext context) {
    final auth = AuthService.instance;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        final isSignedIn = auth.isAuthenticated;

        return Card(
          color: const Color(0xFF181824),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: isSignedIn
                  ? const Color(0xFF10B981).withValues(alpha: 0.4)
                  : const Color(0xFF8B5CF6).withValues(alpha: 0.4),
              width: 1.2,
            ),
          ),
          child: InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const ProfileScreen()),
              );
            },
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: isSignedIn ? const Color(0xFF10B981) : const Color(0xFF8B5CF6),
                    backgroundImage: (isSignedIn && auth.photoUrl != null)
                        ? NetworkImage(auth.photoUrl!)
                        : null,
                    child: (isSignedIn && auth.photoUrl == null)
                        ? Text(
                            auth.displayName.isNotEmpty ? auth.displayName[0].toUpperCase() : 'U',
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 18),
                          )
                        : (!isSignedIn
                            ? const Icon(Icons.person_outline, color: Colors.white, size: 24)
                            : null),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSignedIn ? auth.displayName : 'Sign in with Google',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isSignedIn
                              ? 'Cloud Sync Active • View Profile'
                              : 'Sync library & reading progress across devices',
                          style: TextStyle(
                            fontSize: 12,
                            color: isSignedIn ? const Color(0xFF34D399) : Colors.white.withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.white38),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: Color(0xFF8B5CF6),
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
