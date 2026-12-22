import 'dart:convert';

import '../api.dart';
import '../store/local_value.dart';

/// 노래를 어떻게 넣을지입니다.
enum Vocals { auto, own, none }

/// 만들기 창에 적던 내용입니다. 창을 닫거나 새로고침해도 남고, 대기열에 넣으면 비웁니다.
class MakeDraft {
  const MakeDraft(this.prompt, {this.count = 1});

  static const empty = MakeDraft(MakePrompt());
  static const _key = 'make_draft';

  final MakePrompt prompt;
  final int count;

  Vocals get vocals => prompt.instrumental
      ? Vocals.none
      : prompt.lyrics.isEmpty
      ? Vocals.auto
      : Vocals.own;

  static Future<MakeDraft> load() async {
    final raw = await readLocal(_key);
    if (raw == null || raw.isEmpty) return empty;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return MakeDraft(
        MakePrompt.fromJson(json),
        count: (json['count'] as int? ?? 1).clamp(1, 4),
      );
    } on Object {
      return empty; // 읽을 수 없는 옛 값이면 새로 시작합니다.
    }
  }

  Future<void> save() =>
      writeLocal(_key, jsonEncode({...prompt.toJson(), 'count': count}));
}

List<String> _parts(String idea) =>
    idea.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty).toList();

bool hasSnippet(String idea, String snippet) => _parts(idea).contains(snippet);

/// 스니펫을 설명 뒤에 쉼표로 붙입니다. 이미 붙어 있으면 그것만 뺍니다.
String toggleSnippet(String idea, String snippet) {
  if (hasSnippet(idea, snippet)) {
    return _parts(idea).where((p) => p != snippet).join(', ');
  }
  final base = idea.trimRight().replaceFirst(RegExp(r',$'), '');
  return base.isEmpty ? snippet : '$base, $snippet';
}
