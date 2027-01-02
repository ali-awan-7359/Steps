import 'dart:async';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../logic/story.dart';
import '../../services/story_share.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/story_art.dart';
import '../widgets/touch.dart';

void openStory(BuildContext context, Story story) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => ShareStoryScreen(story),
  ),
);

/// Swipe between designs, pick a colour, and send the picture to a story.
class ShareStoryScreen extends StatefulWidget {
  const ShareStoryScreen(this.story, {super.key});

  final Story story;

  @override
  State<ShareStoryScreen> createState() => _ShareStoryScreenState();
}

class _ShareStoryScreenState extends State<ShareStoryScreen> {
  late final _designs = StoryDesign.of(widget.story);
  late final _keys = [for (final _ in _designs) GlobalKey()];
  final _pages = PageController(viewportFraction: .85);
  int _at = 0;
  // Satellite pictures look best on a dark page.
  late int _paper = widget.story.journey == null ? 0 : 1;
  ImageProvider? _photo;
  List<StoryApp> _apps = const [];
  bool _canSave = false, _busy = false;

  bool get _needsPhoto => _designs[_at] == StoryDesign.photo && _photo == null;

  @override
  void initState() {
    super.initState();
    unawaited(_look());
  }

  Future<void> _look() async {
    final (apps, save) = await StoryShare.options();
    if (!mounted) return;
    setState(() {
      _apps = apps;
      _canSave = save;
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _choosePhoto() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Pictures',
          mimeTypes: ['image/*'],
          uniformTypeIdentifiers: ['public.image'],
        ),
      ],
    );
    if (file == null) return;
    final photo = ResizeImage(
      MemoryImage(await file.readAsBytes()),
      width: 2000,
      height: 2000,
      policy: ResizeImagePolicy.fit,
    );
    if (!mounted) return;
    var fine = true;
    await precacheImage(photo, context, onError: (_, _) => fine = false);
    if (!mounted) return;
    if (!fine) return toast(context, 'This picture could not be opened.');
    setState(() => _photo = photo);
  }

  /// Draws the design on screen at the size of a story, then hands it to [go].
  Future<void> _share(Future<void> Function(Uint8List png) go) async {
    if (_busy) return;
    if (_needsPhoto) return _choosePhoto();
    setState(() => _busy = true);
    try {
      final box = _keys[_at].currentContext!.findRenderObject()!;
      final image = await (box as RenderRepaintBoundary).toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await go(data!.buffer.asUint8List());
    } on PlatformException {
      if (mounted) toast(context, 'That did not work. Try “More”.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send(StoryApp app) => _share((png) async {
    // WhatsApp shows the words under the picture, where links can be tapped.
    final words = app.id == StoryShare.whatsapp;
    if (!words) {
      await Clipboard.setData(const ClipboardData(text: storyLink));
      if (!mounted) return;
      final state = context
          .getInheritedWidgetOfExactType<AppScope>()!
          .notifier!;
      if (app.id == StoryShare.instagram && !state.storyHintSeen) {
        if (await _explain() != true) return;
        unawaited(state.set('story_hint', '1'));
      }
    }
    final sent = await StoryShare.send(
      app.id,
      png,
      words ? widget.story.caption : null,
    );
    if (!sent && mounted) {
      toast(context, '${app.name} did not open. Try “More”.');
    }
  });

  Future<bool?> _explain() => showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            const Text(
              'Make it tappable',
              style: TextStyle(fontSize: 26, fontVariations: wide),
            ),
            const Text(
              'Your link is copied. Instagram only lets you add it yourself, '
              'which takes a few seconds:',
              style: TextStyle(fontSize: 16, height: 1.4),
            ),
            for (final (icon, text) in const [
              (Icons.emoji_emotions, 'Tap the sticker button at the top'),
              (Icons.link, 'Choose “Link”'),
              (Icons.content_paste, 'Paste, then place it where you like'),
            ])
              Row(
                spacing: 14,
                children: [
                  IconBubble(icon, Look.of(context).accent.color),
                  Expanded(
                    child: Text(text, style: const TextStyle(fontSize: 16)),
                  ),
                ],
              ),
            const Note(
              'Anyone who taps it lands on the download page. Without it, '
              'people can still scan the code on the picture.',
            ),
            MainButton(
              label: 'Open Instagram',
              icon: Icons.arrow_forward,
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final papers = Paper.all(Look.of(context).accent);
    final c = Theme.of(context).colorScheme;
    final name = widget.story.name;
    return Scaffold(
      appBar: AppBar(title: const Text('Share as a story')),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (i) {
                  HapticFeedback.selectionClick();
                  setState(() => _at = i);
                },
                children: [
                  for (final (i, d) in _designs.indexed)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      child: FittedBox(
                        child: _card(context, i, d, papers[_paper]),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  for (final (i, p) in papers.indexed)
                    Semantics(
                      button: true,
                      selected: i == _paper,
                      label: p.name,
                      child: InkResponse(
                        radius: 24,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _paper = i);
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(5),
                          child: Container(
                            width: 38,
                            height: 38,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                width: 2,
                                color: i == _paper
                                    ? c.onSurface
                                    : Colors.transparent,
                              ),
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: p.back,
                                border: Border.all(color: c.outline),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (_apps.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: MainButton(
                  label: 'Share picture',
                  icon: Icons.ios_share,
                  onPressed: () => _share(
                    (png) => StoryShare.more(png, name, widget.story.caption),
                  ),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final a in _apps)
                      _Target(
                        a.name,
                        Image.memory(a.icon, width: 52, height: 52),
                        () => _send(a),
                      ),
                    if (_canSave)
                      _Target(
                        'Save',
                        const _Round(Icons.download),
                        () => _share((png) async {
                          final saved = await StoryShare.save(png, name);
                          if (!context.mounted) return;
                          toast(
                            context,
                            saved
                                ? 'Saved to your gallery.'
                                : 'The picture could not be saved.',
                          );
                        }),
                      ),
                    _Target(
                      'More',
                      const _Round(Icons.ios_share),
                      () => _share(
                        (png) =>
                            StoryShare.more(png, name, widget.story.caption),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext context, int i, StoryDesign d, Paper paper) {
    final art = ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: RepaintBoundary(
        key: _keys[i],
        child: StoryArt(widget.story, design: d, paper: paper, photo: _photo),
      ),
    );
    final framed = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Look.of(context).line),
      ),
      child: Semantics(
        image: true,
        label: '${widget.story.over} ${widget.story.big} ${widget.story.under}',
        excludeSemantics: true,
        child: art,
      ),
    );
    if (d != StoryDesign.photo) return framed;
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        framed,
        Positioned(
          top: _photo == null ? 190 : 20,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: paper.band,
              foregroundColor: paper.onBand,
            ),
            onPressed: _choosePhoto,
            icon: const Icon(Icons.add_photo_alternate),
            label: Text(_photo == null ? 'Choose a photo' : 'Change photo'),
          ),
        ),
      ],
    );
  }
}

class _Round extends StatelessWidget {
  const _Round(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.surfaceContainerHighest,
      ),
      child: Icon(icon, color: c.onSurface),
    );
  }
}

/// A place the picture can go to.
class _Target extends StatelessWidget {
  const _Target(this.name, this.picture, this.onTap);

  final String name;
  final Widget picture;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Bouncy(
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: SizedBox(
        width: 80,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            spacing: 6,
            children: [
              picture,
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
