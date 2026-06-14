import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/theme/cf_theme.dart';
import '../../core/clipboard/clipboard_service.dart';
import '../../core/sync/lan_state.dart';

class _FeedEntry {
  final ClipEvent event;
  final DateTime time;
  _FeedEntry(this.event) : time = DateTime.now();
}

class FeedPage extends StatefulWidget {
  const FeedPage({super.key});

  @override
  State<FeedPage> createState() => _FeedPageState();
}

class _FeedPageState extends State<FeedPage> {
  final _entries = <_FeedEntry>[];
  StreamSubscription<ClipEvent>? _sub;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_sub != null) return;
    final lan = context.lanState;
    if (lan == null) return;
    _sub = lan.orchestrator.clipboard.onClip.listen((e) {
      if (mounted) setState(() => _entries.insert(0, _FeedEntry(e)));
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    if (_entries.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.list_alt_rounded, size: 48, color: t.text3),
          const SizedBox(height: 12),
          Text('复制点什么，记录就会出现在这里',
              style: cfUI(size: 14, color: t.text3)),
        ]),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 80),
      itemCount: _entries.length,
      separatorBuilder: (context, i) => const SizedBox(height: 10),
      itemBuilder: (_, i) => _FeedCard(entry: _entries[i]),
    );
  }
}

class _FeedCard extends StatelessWidget {
  final _FeedEntry entry;
  const _FeedCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final e = entry.event;
    final h = entry.time.hour.toString().padLeft(2, '0');
    final m = entry.time.minute.toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Container(
          width: 36,
          height: 36,
          decoration:
              BoxDecoration(color: t.hover, borderRadius: BorderRadius.circular(8)),
          child: Icon(
            e.isImage ? Icons.image_outlined : Icons.short_text_rounded,
            size: 18,
            color: t.text2,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              e.isImage ? '图片' : e.content,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: cfUI(size: 13, color: t.text),
            ),
            const SizedBox(height: 3),
            Text('$h:$m', style: cfUI(size: 11, color: t.text3)),
          ]),
        ),
      ]),
    );
  }
}
