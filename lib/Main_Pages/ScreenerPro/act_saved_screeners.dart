import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:optionxi/Main_Pages/ScreenerPro/act_custom_screener_pro.dart';
import 'package:optionxi/Main_Pages/ScreenerPro/premium_card.dart';

// ═══════════════════════════════════════════════════════════════
//  SAVED SCANNERS — redesign
//  • Models, services, theme come from screener_pro_page.dart
//    (single SavedScanner class → no more cross-file type mismatch,
//    scanner is passed as an object, not a hand-built Map)
//  • Rules shown in plain English
//  • pickMode = true  → opened from the screener; "Run" returns the scanner
//  • pickMode = false → standalone route; "Run" opens /screenerpro
// ═══════════════════════════════════════════════════════════════

class SavedScannersPage extends StatefulWidget {
  final bool pickMode;
  const SavedScannersPage({super.key, this.pickMode = false});

  @override
  State<SavedScannersPage> createState() => _SavedScannersPageState();
}

class _SavedScannersPageState extends State<SavedScannersPage> {
  final _svc = ScannerFirebaseService();
  final _subs = SubscriptionService();

  List<SavedScanner> _scanners = [];
  SubscriptionInfo _info = SubscriptionInfo.free;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final r = await Future.wait([
        _svc.fetchScanners(),
        _subs.fetchSubscriptionInfo(),
      ]);
      if (!mounted) return;
      setState(() {
        _scanners = r[0] as List<SavedScanner>;
        _info = r[1] as SubscriptionInfo;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ── actions ─────────────────────────────────

  void _run(SavedScanner s) {
    HapticFeedback.selectionClick();
    if (widget.pickMode) {
      Navigator.pop(context, s);
    } else {
      Get.toNamed('/screenerpro', arguments: s, preventDuplicates: false);
    }
  }

  void _newScanner() {
    if (widget.pickMode) {
      Navigator.pop(context);
    } else {
      Get.toNamed('/screenerpro', preventDuplicates: false);
    }
  }

  Future<void> _rename(SavedScanner s) async {
    final r = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => ScannerNameDialog(
        title: 'Rename scanner',
        confirmLabel: 'Save',
        initialName: s.name,
        initialNote: s.description ?? '',
      ),
    );
    if (r == null || !mounted) return;
    final desc = (r['desc'] ?? '').isEmpty ? null : r['desc'];
    final err = await _svc.updateScanner(s.id, r['name']!, desc);
    if (!mounted) return;
    if (err != null) {
      sxSnack(context, err, ok: false);
    } else {
      sxSnack(context, 'Scanner updated');
      _load(silent: true);
    }
  }

  Future<void> _delete(SavedScanner s) async {
    final c = Sx.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: c.surface,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Delete “${s.name}”?',
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: c.text)),
                const SizedBox(height: 6),
                Text('This can’t be undone. Your rules for it will be gone.',
                    style: TextStyle(fontSize: 13, height: 1.4, color: c.sub)),
                const SizedBox(height: 18),
                Row(children: [
                  Expanded(
                      child: SxButton(
                          label: 'Keep it',
                          kind: SxBtnKind.secondary,
                          height: 46,
                          onTap: () => Navigator.pop(ctx, false))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: SxButton(
                          label: 'Delete',
                          kind: SxBtnKind.danger,
                          height: 46,
                          onTap: () => Navigator.pop(ctx, true))),
                ]),
              ]),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await _svc.deleteScanner(s.id);
    if (!mounted) return;
    sxSnack(context, 'Scanner deleted');
    _load(silent: true);
  }

  void _upgrade() =>
      showDialog(context: context, builder: (_) => const PremiumDialogCust());

  // ── build ───────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: c.text),
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Saved scanners',
              style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: c.text)),
          if (!_loading && _error == null)
            Text(
                _scanners.isEmpty
                    ? 'Nothing saved yet'
                    : '${_scanners.length} of ${_info.limit} used',
                style: TextStyle(fontSize: 12, color: c.sub)),
        ]),
      ),
      floatingActionButton: (_scanners.isEmpty || _loading || _error != null)
          ? null
          : FloatingActionButton.extended(
              onPressed: _newScanner,
              backgroundColor: c.accent,
              foregroundColor: c.onAccent,
              elevation: 0,
              icon: const Icon(Icons.add_rounded),
              label: const Text('New scanner',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ),
      body: _body(c),
    );
  }

  Widget _body(Sx c) {
    if (_loading) {
      return Center(
          child: CircularProgressIndicator(color: c.accent, strokeWidth: 2.5));
    }
    if (_error != null) {
      return SxEmpty(
        icon: Icons.cloud_off_rounded,
        title: 'Couldn’t load your scanners',
        subtitle: 'Check your connection and try again.',
        action:
            SxButton(label: 'Try again', height: 46, fill: false, onTap: _load),
      );
    }
    if (_scanners.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: SxEmpty(
            icon: Icons.bookmark_border_rounded,
            title: 'No saved scanners yet',
            subtitle:
                'Set up rules once, save them, and re-run in one tap whenever you want fresh results.',
            action: SxButton(
              label: widget.pickMode ? 'Back to screener' : 'Create a scanner',
              icon: Icons.add_rounded,
              height: 48,
              fill: false,
              onTap: _newScanner,
            ),
          ),
        ),
      );
    }
    return RefreshIndicator(
      color: c.accent,
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          _usage(c),
          const SizedBox(height: 14),
          for (final s in _scanners)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _SavedCard(
                key: ValueKey(s.id),
                scanner: s,
                onRun: () => _run(s),
                onRename: () => _rename(s),
                onDelete: () => _delete(s),
              ),
            ),
        ],
      ),
    );
  }

  Widget _usage(Sx c) {
    final used = _scanners.length;
    final max = _info.limit;
    final pct = (used / max).clamp(0.0, 1.0);
    final full = used >= max;
    final color = full ? c.loss : (pct >= 0.7 ? c.caution : c.gain);
    return SxCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      radius: 14,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(
                full
                    ? 'You’ve used all $max slots'
                    : '$used of $max slots used',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: full ? c.loss : c.text)),
          ),
          if (!_info.isTopPlan)
            GestureDetector(
              onTap: _upgrade,
              child: Text('Get more',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: c.accent)),
            ),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 6,
            backgroundColor: c.surface2,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ]),
    );
  }
}

// ─────────────────────────────────────────────
// SAVED CARD
// ─────────────────────────────────────────────

String _timeAgo(DateTime dt) {
  final d = DateTime.now().difference(dt);
  if (d.inDays >= 30) return '${(d.inDays / 30).floor()} mo ago';
  if (d.inDays >= 1) return '${d.inDays}d ago';
  if (d.inHours >= 1) return '${d.inHours}h ago';
  if (d.inMinutes >= 1) return '${d.inMinutes}m ago';
  return 'just now';
}

class _SavedCard extends StatefulWidget {
  final SavedScanner scanner;
  final VoidCallback onRun;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  const _SavedCard({
    super.key,
    required this.scanner,
    required this.onRun,
    required this.onRename,
    required this.onDelete,
  });

  @override
  State<_SavedCard> createState() => _SavedCardState();
}

class _SavedCardState extends State<_SavedCard> {
  bool _all = false;
  static const _preview = 2;

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    final s = widget.scanner;
    final rules = s.filters.where((f) => f.isComplete).toList();
    final shown = _all ? rules : rules.take(_preview).toList();
    final hidden = rules.length - shown.length;
    final hasNote = s.description != null && s.description!.isNotEmpty;

    return SxCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 4, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                            color: c.text)),
                    const SizedBox(height: 3),
                    Text('Saved ${_timeAgo(s.createdAt)}',
                        style: TextStyle(fontSize: 11.5, color: c.sub)),
                  ]),
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_horiz_rounded, color: c.sub),
              color: c.surface,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              onSelected: (v) =>
                  v == 'rename' ? widget.onRename() : widget.onDelete(),
              itemBuilder: (_) => [
                PopupMenuItem(
                    value: 'rename',
                    child: Text('Rename or add note',
                        style: TextStyle(color: c.text, fontSize: 14))),
                PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete',
                        style: TextStyle(color: c.loss, fontSize: 14))),
              ],
            ),
          ]),
        ),
        if (hasNote)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Text(s.description!,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, height: 1.4, color: c.sub)),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (rules.isEmpty && s.searchTerm.isEmpty)
              Text('No rules in this scanner.',
                  style: TextStyle(fontSize: 12.5, color: c.sub)),
            for (final f in shown)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child:
                            Icon(Icons.check_rounded, size: 15, color: c.gain),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(f.sentence,
                              style: TextStyle(
                                  fontSize: 13, height: 1.35, color: c.text))),
                    ]),
              ),
            if (s.searchTerm.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Icon(Icons.search_rounded, size: 15, color: c.sub),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text('Name contains “${s.searchTerm}”',
                          style: TextStyle(fontSize: 13, color: c.text))),
                ]),
              ),
            if (hidden > 0 || (_all && rules.length > _preview))
              GestureDetector(
                onTap: () => setState(() => _all = !_all),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                      _all
                          ? 'Show fewer'
                          : 'Show $hidden more rule${hidden == 1 ? '' : 's'}',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: c.accent)),
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: SxButton(
            label: 'Run scanner',
            icon: Icons.play_arrow_rounded,
            height: 46,
            onTap: widget.onRun,
          ),
        ),
      ]),
    );
  }
}
