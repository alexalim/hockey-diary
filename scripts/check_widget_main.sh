#!/usr/bin/env bash
# 위젯 확장의 @main 은 WidgetBundle 이어야 한다. 위젯 하나(Widget)에 붙어도 빌드는 통과하지만,
# 그러면 그 위젯 하나만 등록되고 나머지(이번 주 위젯·루틴 실시간 활동)는 조용히 사라진다(11-26~11-30 실제로 그랬다).
set -euo pipefail
f="${1:-HockeyDiaryWidgets/Widgets.swift}"
decl=$(awk '/^@main/{m=1; next} m && /^[[:space:]]*(struct|final class|class)[[:space:]]/{print; exit}' "$f")
if [[ "$decl" == *": WidgetBundle"* ]]; then
  echo "ok: @main → $decl"
else
  echo "::error file=$f::@main 이 WidgetBundle 이 아니다: ${decl:-없음}"; exit 1
fi
