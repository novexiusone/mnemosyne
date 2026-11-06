import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import '../../widgets/input_decoration.dart';
import '../../widgets/surface.dart';
import 'rating_bar.dart';
import 'review_session.dart';
import 'review_text.dart';
import 'session_summary.dart';
import 'swipeable_card.dart';

const _tabular = [FontFeature.tabularFigures()];

/// The learning mode: asks one card at a time and lets the user rate it. Pops
/// when closed; every rating is already saved by then.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, required this.store, this.deckId});

  final LocalStore store;
  final String? deckId;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late final _session = ReviewSession(widget.store, deckId: widget.deckId)
    ..load();
  final _typed = TextEditingController();

  @override
  void dispose() {
    _session.dispose();
    _typed.dispose();
    super.dispose();
  }

  void _reveal() {
    _session.reveal(typed: _typed.text);
    _typed.clear();
  }

  void _skipAsAgain() {
    _typed.clear();
    _session.skipAsAgain();
  }

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return ListenableBuilder(
      listenable: _session,
      builder: (context, _) {
        final card = _session.current;
        return Scaffold(
          backgroundColor: colors.page,
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SessionHeader(
                  session: _session,
                  onClose: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: _session.loading
                      ? const Center(child: CircularProgressIndicator())
                      : card == null
                      ? _finished(context)
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                          child: _CardEntrance(
                            key: ValueKey('${card.id}-${_session.reviewed}'),
                            child: SwipeableCard(
                              enabled: !_session.busy,
                              canReveal: !_session.revealed,
                              onSwipeUp: _reveal,
                              onSwipeRight: _skipAsAgain,
                              child: _ReviewCard(
                                card: card,
                                session: _session,
                                typed: _typed,
                                onReveal: _reveal,
                              ),
                            ),
                          ),
                        ),
                ),
                if (card != null && !_session.loading) _actions(colors),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _finished(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight - 32),
        child: Center(
          child: SessionSummary(
            results: _session.results,
            onCheckAgain: _session.load,
            onClose: () => Navigator.of(context).pop(),
          ),
        ),
      ),
    ),
  );

  Widget _actions(MnemosyneColors colors) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_session.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                tr('Die Bewertung konnte nicht gespeichert werden.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.danger),
              ),
            ),
          ),
        if (_session.revealed)
          RatingBar(
            intervalFor: _session.intervalFor,
            enabled: !_session.busy,
            onRate: _session.rate,
          )
        else
          FilledButton(
            onPressed: _reveal,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(68),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radiusControl),
              ),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(tr('Antwort zeigen')),
          ),
      ],
    ),
  );
}

class _SessionHeader extends StatelessWidget {
  const _SessionHeader({required this.session, required this.onClose});

  final ReviewSession session;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final queue = session.queue;
    int count(bool Function(int state) matches) =>
        queue.where((card) => matches(card.scheduling.state)).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: onClose,
                tooltip: tr('Sitzung beenden'),
                icon: const Icon(Icons.close),
              ),
              Expanded(
                child: Text(
                  session.current?.deckName ?? tr('Lernen'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              _Count(count((state) => state == 0), tr('Neu'), colors.accent),
              const SizedBox(width: 12),
              _Count(
                count((state) => state == 1 || state == 3),
                tr('Lernen'),
                colors.danger,
              ),
              const SizedBox(width: 12),
              _Count(
                count((state) => state == 2),
                tr('Fällig'),
                colors.success,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 10, top: 2),
            child: Row(
              children: [
                Expanded(
                  child: LinearProgressIndicator(
                    value: session.total == 0
                        ? 0
                        : session.reviewed / session.total,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(999),
                    color: colors.accent,
                    backgroundColor: colors.track,
                    semanticsLabel: tr('Fortschritt der Sitzung'),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${session.reviewed} / ${session.total}',
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.muted,
                    fontFeatures: _tabular,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.value, this.label, this.tone);

  final int value;
  final String label;
  final Color tone;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$value ',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: tone,
            fontFeatures: _tabular,
          ),
        ),
        TextSpan(
          text: label,
          style: TextStyle(color: MnemosyneColors.of(context).muted),
        ),
      ],
    ),
    style: const TextStyle(fontSize: 13),
  );
}

/// Lets each new card rise into place, the desktop's `card-in` animation.
class _CardEntrance extends StatelessWidget {
  const _CardEntrance({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 350),
      curve: const Cubic(0.3, 1.3, 0.5, 1),
      child: child,
      builder: (context, progress, child) => Opacity(
        opacity: progress.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - progress)),
          child: Transform.scale(scale: 0.985 + 0.015 * progress, child: child),
        ),
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({
    required this.card,
    required this.session,
    required this.typed,
    required this.onReveal,
  });

  final CardView card;
  final ReviewSession session;
  final TextEditingController typed;
  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final revealed = session.revealed;
    final answer = reviewAnswer(card);
    return Center(
      child: SizedBox(
        width: double.infinity,
        child: Surface(
          floating: true,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CardBadges(card: card),
              Flexible(
                child: SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 280),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Semantics(
                        liveRegion: true,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _CardText(
                              reviewQuestion(card, revealed: revealed),
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                                letterSpacing: -0.28,
                              ),
                            ),
                            if (card.kind == CardKind.typein && !revealed) ...[
                              const SizedBox(height: 24),
                              TextField(
                                controller: typed,
                                autofocus: true,
                                autocorrect: false,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => onReveal(),
                                decoration: inputDecoration(
                                  context,
                                  hint: tr('Antwort'),
                                ),
                              ),
                            ],
                            if (!revealed && card.hint.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              _HintReveal(
                                key: ValueKey(card.id),
                                hint: card.hint,
                              ),
                            ],
                            if (revealed && card.kind == CardKind.typein) ...[
                              const SizedBox(height: 24),
                              _TypedResult(
                                correct: session.typedCorrectly ?? false,
                                answer: answer,
                              ),
                            ] else if (revealed && answer.isNotEmpty) ...[
                              const SizedBox(height: 24),
                              Divider(color: colors.border, height: 1),
                              const SizedBox(height: 24),
                              _CardText(
                                answer,
                                style: const TextStyle(
                                  fontSize: 18,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardBadges extends StatelessWidget {
  const _CardBadges({required this.card});

  final CardView card;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final (label, tone) = switch (card.scheduling.state) {
      0 => (tr('Neu'), colors.accent),
      2 => (tr('Fällig'), colors.success),
      _ => (tr('Lernen'), colors.danger),
    };
    return Row(
      children: [
        _Badge(label, tone),
        if (card.kind == CardKind.cloze) ...[
          const SizedBox(width: 6),
          _Badge(
            tr('Lücke c{index}', {'index': card.clozeIndex}),
            colors.muted,
          ),
        ],
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.label, this.tone);

  final String label;
  final Color tone;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: tone.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tone),
    ),
  );
}

class _TypedResult extends StatelessWidget {
  const _TypedResult({required this.correct, required this.answer});

  final bool correct;
  final String answer;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: correct ? colors.successSoft : colors.dangerSoft,
        borderRadius: BorderRadius.circular(radiusControl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            correct ? tr('Richtig') : tr('Noch nicht richtig'),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: correct ? colors.success : colors.danger,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr('Richtige Antwort: {answer}', {
              'answer': answer.replaceAll('|', ' ${tr('oder')} '),
            }),
          ),
        ],
      ),
    );
  }
}

class _CardText extends StatelessWidget {
  const _CardText(this.markdown, {required this.style});

  final String markdown;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final base = style.copyWith(color: colors.foreground);
    return MarkdownBody(
      data: withoutInlineFormatting(markdown),
      fitContent: false,
      styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
        p: base,
        listBullet: base,
        strong: base.copyWith(fontWeight: FontWeight.w700),
        textAlign: WrapAlignment.center,
        codeblockDecoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      // Local media is not synced yet, so a relative image shows its alt text.
      imageBuilder: (uri, title, alt) => uri.isScheme('https')
          ? Image.network(
              uri.toString(),
              semanticLabel: alt,
              errorBuilder: (_, _, _) => Text(alt ?? tr('Bild'), style: base),
            )
          : Text(alt ?? tr('Bild'), style: base),
    );
  }
}

/// Keeps a card's hint hidden until it is asked for.
class _HintReveal extends StatefulWidget {
  const _HintReveal({super.key, required this.hint});

  final String hint;

  @override
  State<_HintReveal> createState() => _HintRevealState();
}

class _HintRevealState extends State<_HintReveal> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    if (_open) {
      return Text(
        widget.hint,
        textAlign: TextAlign.center,
        style: TextStyle(color: MnemosyneColors.of(context).muted),
      );
    }
    return Center(
      child: TextButton.icon(
        onPressed: () => setState(() => _open = true),
        icon: const Icon(Icons.lightbulb_outline, size: 18),
        label: Text(tr('Hinweis')),
      ),
    );
  }
}
