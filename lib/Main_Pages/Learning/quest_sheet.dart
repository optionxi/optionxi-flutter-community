import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import 'package:optionxi/Main_Pages/Learning/act_learn_optionxi.dart';
import 'package:optionxi/Main_Pages/Learning/fastapi_onboarding.dart';

// ─────────────────────────────────────────────────────────────
// Daily quiz sheet: question → inline feedback → result.
// Pops `true` when the user wants to open the page.
// Assets: assets/lottie/quest_success.json, quest_fail.json
// ─────────────────────────────────────────────────────────────

class QuestSheet extends StatefulWidget {
  final DailyQuest quest;
  const QuestSheet({super.key, required this.quest});

  @override
  State<QuestSheet> createState() => _QuestSheetState();
}

class _QuestSheetState extends State<QuestSheet> {
  String? _selected, _correct, _error;
  final _wrong = <String>{};
  bool _busy = false;
  bool _showResult = false;
  int _xp = 0;
  late int _left = widget.quest.attemptsLeft;

  bool get _locked => _busy || _correct != null || _left <= 0;

  Future<void> _submit() async {
    final pick = _selected!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await OnboardingClient.answerQuest(widget.quest.id, pick);
      if (!mounted) return;
      setState(() {
        _left = r.attemptsLeft;
        if (r.correct) {
          _correct = pick;
          _xp = r.xp.toInt();
        } else {
          _wrong.add(pick);
          _selected = null;
        }
      });
      r.correct ? HapticFeedback.mediumImpact() : HapticFeedback.heavyImpact();
      if (r.correct || r.attemptsLeft <= 0) {
        // let the user see which option turned green/red first
        await Future.delayed(const Duration(milliseconds: 800));
        if (mounted) setState(() => _showResult = true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = "Couldn't check your answer. Try again.");
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: SingleChildScrollView(
              key: ValueKey(_showResult),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: _showResult ? _result() : _question(),
            ),
          ),
        ),
      );

  Widget _question() {
    final q = widget.quest;
    const ink = TextStyle(color: DColors.ink);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(q.title,
            style: ink.copyWith(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text(q.description, style: ink.copyWith(height: 1.5)),
        const SizedBox(height: 14),
        Text(q.prompt, style: ink.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        for (final o in q.options) _option(o),
        if (_error != null)
          _banner(_error!)
        else if (_wrong.isNotEmpty && _left > 0)
          _banner(
              'Not quite. $_left ${_left == 1 ? 'try' : 'tries'} left, check the page.'),
        const SizedBox(height: 4),
        DButton(
          text: _busy ? 'Checking...' : 'Check answer',
          onPressed: _selected == null || _locked ? null : _submit,
        ),
        TextButton.icon(
          onPressed: _locked ? null : () => Navigator.pop(context, true),
          icon: const Icon(Icons.open_in_new_rounded),
          label: const Text('Open page to find it'),
        ),
        if (_wrong.isEmpty)
          Text('$_left ${_left == 1 ? 'try' : 'tries'} left',
              textAlign: TextAlign.center,
              style: const TextStyle(color: DColors.grey, fontSize: 12)),
      ],
    );
  }

  Widget _option(String o) {
    final right = _correct == o;
    final wrong = _wrong.contains(o);
    final picked = _selected == o;
    final accent = right
        ? DColors.green
        : wrong
            ? DColors.red
            : picked
                ? DColors.blue
                : DColors.border;
    final fill = right
        ? DColors.cardGreen
        : wrong
            ? const Color(0xFFFFE9E9)
            : picked
                ? DColors.cardBlue
                : Colors.white;

    final tile = Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        selected: picked,
        child: Material(
          color: fill,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: accent, width: 2)),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap:
                _locked || wrong ? null : () => setState(() => _selected = o),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Expanded(
                  child: Text(o,
                      style: const TextStyle(
                          color: DColors.ink, fontWeight: FontWeight.w700)),
                ),
                if (right || wrong)
                  Icon(
                      right ? Icons.check_circle_rounded : Icons.cancel_rounded,
                      color: accent),
              ]),
            ),
          ),
        ),
      ),
    );

    if (!wrong || MediaQuery.of(context).disableAnimations) return tile;
    // one-time shake when an option is marked wrong
    return TweenAnimationBuilder<double>(
      key: ValueKey('wrong-$o'),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      builder: (_, t, child) => Transform.translate(
        offset: Offset(math.sin(t * math.pi * 6) * 8 * (1 - t), 0),
        child: child,
      ),
      child: tile,
    );
  }

  Widget _banner(String text) => Semantics(
        liveRegion: true,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: const Color(0xFFFFF1DC),
              borderRadius: BorderRadius.circular(12)),
          child: Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: DColors.ink, fontWeight: FontWeight.w700)),
        ),
      );

  Widget _result() {
    final won = _correct != null;
    final still = MediaQuery.of(context).disableAnimations;
    final icon = Icon(won ? Icons.check_circle_rounded : Icons.schedule_rounded,
        size: 96, color: won ? DColors.green : DColors.orange);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 160,
          child: still
              ? icon
              : Lottie.asset(
                  'assets/lottie/quest_${won ? 'success' : 'fail'}.json',
                  repeat: false,
                  errorBuilder: (_, __, ___) => icon,
                ),
        ),
        Semantics(
          liveRegion: true,
          child: Text(won ? 'Correct!' : 'Out of tries',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: DColors.ink)),
        ),
        const SizedBox(height: 8),
        if (won) ...[
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: _xp.toDouble()),
            duration: Duration(milliseconds: still ? 0 : 900),
            curve: Curves.easeOut,
            builder: (_, v, __) => Text('+${v.round()} XP',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: DColors.blue,
                    fontSize: 22,
                    fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: DColors.cardGreen,
                borderRadius: BorderRadius.circular(20)),
            child: Column(children: [
              Text(widget.quest.prompt,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: DColors.grey, fontSize: 13)),
              const SizedBox(height: 6),
              Text(_correct!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: DColors.greenDark,
                      fontSize: 17,
                      fontWeight: FontWeight.w800)),
            ]),
          ),
        ] else
          const Text('A new quiz arrives tomorrow.',
              textAlign: TextAlign.center,
              style: TextStyle(color: DColors.grey)),
        const SizedBox(height: 20),
        DButton(
          text: won ? 'Continue' : 'Got it',
          color: won ? DColors.green : DColors.blue,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }
}
