import 'package:flutter/material.dart';

import '../api.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import 'deck.dart';

/// 곡을 만드는 단계입니다. 모델 준비처럼 끝을 알 수 없는 일은 퍼센트 없이 단계로만 보이고,
/// 퍼센트는 소리가 나오기 시작한 뒤에만 셉니다. 소리가 나오면 바로 듣는 단추가 생깁니다.
class MakeMeter extends StatelessWidget {
  const MakeMeter({
    super.key,
    required this.job,
    required this.onCancel,
    this.onHear,
  });

  final Job job;
  final VoidCallback onCancel;
  final VoidCallback? onHear;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final sounding = job.stage == MakeStep.sounding;
    final total = job.duration ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final step in MakeStep.values) ...[
              if (step.index > 0) const SizedBox(width: 6),
              Expanded(
                // 소리를 만드는 단계가 가장 길어 막대도 길게 둡니다.
                flex: step == MakeStep.sounding ? 2 : 1,
                child: _step(context, s, step),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sounding
                        ? s.makingPct((job.progress.clamp(0, 1) * 100).round())
                        : s.makeStep(job.stage),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: DeckColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sounding && total > 0
                        ? '${formatTime(job.heard)} / ${formatTime(total)}'
                        : job.detail,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: DeckColors.dim,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (job.canHear && onHear != null) ...[
              FilledButton.icon(
                key: const Key('job-hear'),
                style: FilledButton.styleFrom(
                  backgroundColor: Palette.butter,
                  foregroundColor: Palette.ink,
                  minimumSize: const Size(0, 54),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: onHear,
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(s.hearNow),
              ),
              const SizedBox(width: 8),
            ],
            DeckStop(onTap: onCancel),
          ],
        ),
      ],
    );
  }

  Widget _step(BuildContext context, S s, MakeStep step) {
    final now = step == job.stage;
    final done = step.index < job.stage.index;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            height: 6,
            child: now && step != MakeStep.sounding && !reducedMotion(context)
                ? const LinearProgressIndicator(
                    backgroundColor: DeckColors.track,
                    color: DeckColors.bar,
                  )
                : TweenAnimationBuilder<double>(
                    tween: Tween(
                      end: done
                          ? 1
                          : !now
                          ? 0
                          : step == MakeStep.sounding
                          ? job.progress.clamp(0, 1)
                          : .5,
                    ),
                    duration: const Duration(milliseconds: 600),
                    builder: (_, v, _) => LinearProgressIndicator(
                      value: v,
                      backgroundColor: DeckColors.track,
                      color: DeckColors.bar,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          s.makeStepShort(step),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: now ? FontWeight.w700 : FontWeight.w500,
            color: now ? DeckColors.text : DeckColors.dim,
          ),
        ),
      ],
    );
  }
}
