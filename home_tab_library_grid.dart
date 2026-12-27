part of 'home_tab.dart';

/// Signed out: the YouTube sign-in. Signed in: Liked Songs and the person's
/// YouTube playlists as a two-column grid at the top of Home.
class _HomeLibraryGrid extends ConsumerStatefulWidget {
  const _HomeLibraryGrid();

  @override
  ConsumerState<_HomeLibraryGrid> createState() => _HomeLibraryGridState();
}

class _HomeLibraryGridState extends ConsumerState<_HomeLibraryGrid> {
  final _clientId = TextEditingController();
  final _secret = TextEditingController();

  @override
  void dispose() {
    _clientId.dispose();
    _secret.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform) return const SizedBox.shrink();
    final youtube = ref.watch(youtubeProvider);
    final inset = 16 + homeContentInset(context);
    final playlists = youtube.value;
    return Padding(
      padding: EdgeInsets.fromLTRB(inset, 8, inset, 8),
      child: youtube.isLoading
          ? const Center(child: CircularProgressIndicator())
          : playlists == null
          ? _signIn(youtube.hasError ? '${youtube.error}' : null)
          : _grid(playlists),
    );
  }

  Widget _signIn(String? error) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: _clientId,
          decoration: const InputDecoration(labelText: 'Google Client ID'),
        ),
      ),
      Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: _secret,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Google Client Secret'),
        ),
      ),
      ExpressiveButton(
        onPressed: () {
          final id = _clientId.text.trim();
          final secret = _secret.text.trim();
          if (id.isEmpty || secret.isEmpty) return;
          ref.read(youtubeProvider.notifier).signIn(id, secret);
        },
        icon: const Icon(Icons.login),
        child: const Text('Log in with YouTube'),
      ),
      if (error != null) Text(error),
    ],
  );

  Widget _grid(List<YouTubePlaylist> playlists) {
    void open(String url) =>
        launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    final fallback = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Icon(Icons.queue_music),
    );
    final tiles = <Widget>[
      _HomeGridTile(
        title: 'Liked Songs',
        cover: const ColoredBox(
          color: Color(0xFF5038A0),
          child: Icon(Icons.favorite, color: Colors.white),
        ),
        onTap: () => open('https://music.youtube.com/playlist?list=LM'),
      ),
      for (final playlist in playlists)
        _HomeGridTile(
          title: playlist.name,
          cover: playlist.cover == null
              ? fallback
              : LocalOrNetworkCoverImage(
                  url: playlist.cover!,
                  width: 56,
                  height: 56,
                  networkCacheWidth: 168,
                  placeholder: (_) => fallback,
                ),
          onTap: () => open(playlist.url),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 720 ? 4 : 2;
            final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tile in tiles) SizedBox(width: width, child: tile),
              ],
            );
          },
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: () => ref.read(youtubeProvider.notifier).signOut(),
            child: const Text('Log out of YouTube'),
          ),
        ),
      ],
    );
  }
}

class _HomeGridTile extends StatelessWidget {
  const _HomeGridTile({
    required this.title,
    required this.cover,
    required this.onTap,
  });

  final String title;
  final Widget cover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            SizedBox.square(dimension: 56, child: cover),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}
