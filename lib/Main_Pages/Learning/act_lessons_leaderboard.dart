import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:optionxi/Main_Pages/Learning/act_learn_optionxi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef _Entry = ({int rank, String name, String avatar, int xp, bool isMe});

class LeaderboardPage extends StatelessWidget {
  const LeaderboardPage({super.key});

  @override
  Widget build(BuildContext context) => const DefaultTabController(
        length: 2,
        child: _Scaffold(),
      );
}

class _Scaffold extends StatelessWidget {
  const _Scaffold();

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: DColors.scaffold,
        appBar: AppBar(
          backgroundColor: DColors.scaffold,
          foregroundColor: DColors.ink,
          elevation: 0,
          title: const Text('Leaderboard',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19)),
          bottom: const TabBar(
            labelColor: DColors.blue,
            unselectedLabelColor: DColors.grey,
            indicatorColor: DColors.blue,
            tabs: [Tab(text: 'This week'), Tab(text: 'All time')],
          ),
        ),
        body: const TabBarView(
          children: [_Board(weekly: true), _Board(weekly: false)],
        ),
      );
}

class _Board extends StatefulWidget {
  final bool weekly;
  const _Board({required this.weekly});

  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> with AutomaticKeepAliveClientMixin {
  late Future<List<_Entry>> _future = _load();

  @override
  bool get wantKeepAlive => true;

  Future<List<_Entry>> _load() async {
    final data =
        await Supabase.instance.client.rpc('opxi_leaderboard', params: {
      'p_uid': FirebaseAuth.instance.currentUser!.uid,
      'p_weekly': widget.weekly,
    }) as List;
    return [
      for (final r in data)
        (
          rank: (r['rank'] as num).toInt(),
          name: r['name'] as String,
          avatar: r['avatar'] as String,
          xp: (r['xp'] as num).toInt(),
          isMe: r['is_me'] as bool,
        )
    ];
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _future = next);
    try {
      await next;
    } catch (_) {} // FutureBuilder shows the error
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<List<_Entry>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          debugPrint('leaderboard: ${snap.error}');
          return Center(
            child: TextButton(
                onPressed: _refresh,
                child: const Text("Couldn't load the leaderboard. Retry")),
          );
        }
        final all = snap.data!;
        final top = all.where((e) => e.rank <= 50).toList();
        final me = all.where((e) => e.isMe).firstOrNull;

        return Column(children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  if (top.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 80),
                      child: Text(
                          'No XP yet. Finish a lesson to take first place.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: DColors.grey)),
                    )
                  else
                    _podium(top),
                  const SizedBox(height: 16),
                  for (final e in top.skip(3)) _tile(e),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: me != null
                  ? _tile(me)
                  : const Text('Earn XP to get your rank.',
                      style: TextStyle(color: DColors.grey)),
            ),
          ),
        ]);
      },
    );
  }

  // 2nd, 1st, 3rd
  Widget _podium(List<_Entry> top) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final i in [1, 0, 2])
            Expanded(
              child: i < top.length ? _step(top[i], i) : const SizedBox(),
            ),
        ],
      );

  Widget _step(_Entry e, int i) {
    const medals = [DColors.gold, Color(0xFF98A2B3), Color(0xFFB7773D)];
    const heights = [96.0, 72.0, 56.0];
    return Column(children: [
      Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(shape: BoxShape.circle, color: medals[i]),
        child: _avatar(e.avatar, i == 0 ? 80 : 60),
      ),
      const SizedBox(height: 6),
      Text(e.isMe ? 'You' : e.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style:
              const TextStyle(color: DColors.ink, fontWeight: FontWeight.w800)),
      Text('${e.xp} XP',
          style: const TextStyle(color: DColors.grey, fontSize: 12)),
      const SizedBox(height: 6),
      Container(
        height: heights[i],
        margin: const EdgeInsets.symmetric(horizontal: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: medals[i].withOpacity(0.18),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
        ),
        child: Text('${e.rank}',
            style: TextStyle(
                color: medals[i], fontSize: 28, fontWeight: FontWeight.w900)),
      ),
    ]);
  }

  Widget _tile(_Entry e) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: e.isMe ? DColors.cardBlue : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: e.isMe ? DColors.blue : DColors.border),
        ),
        child: Row(children: [
          SizedBox(
              width: 36,
              child: Text('${e.rank}',
                  style: const TextStyle(
                      color: DColors.grey, fontWeight: FontWeight.w800))),
          _avatar(e.avatar, 40),
          const SizedBox(width: 12),
          Expanded(
            child: Text(e.isMe ? 'You' : e.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: DColors.ink, fontWeight: FontWeight.w700)),
          ),
          Text('${e.xp} XP',
              style: const TextStyle(
                  color: DColors.blue, fontWeight: FontWeight.w800)),
        ]),
      );

  Widget _avatar(String url, double size) => ClipOval(
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            width: size,
            height: size,
            color: DColors.cardBlue,
            child: Icon(Icons.person_rounded,
                color: DColors.blue, size: size * 0.6),
          ),
        ),
      );
}
