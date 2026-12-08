#!/usr/bin/env bash
# CI çıktısını commit annotation'larına çevirir. GitHub her annotation'ı
# ~4 KB'ta keser ve adım başına 10 hata/10 uyarı annotation'ı kabul eder;
# bu yüzden çıktı süzülüp 3.800 karakterlik parçalara bölünür.
# Kullanım: annotate.sh <başlık> <dosya> <outcome>
set -u
title=$1 file=$2 outcome=$3
[ -f "$file" ] || exit 0

if [ "$title" = "analyze" ]; then
  infos=$(grep -c ' info • ' "$file" || true)
  body=$(grep -E '^ *(error|warning) • ' "$file" | sed -E 's/^ +//; s#/home/runner/work/[^ ]+/lib/#lib/#')
  body="${body}"$'\n'"(info sayısı: ${infos}) $(grep -E 'issues? found|No issues found' "$file")"
elif [ "$title" = "pub get" ] && [ "$outcome" = "success" ]; then
  body=$(grep -E '^(Changed|Got) ' "$file")
else
  body=$(grep -vE '^\s*$' "$file" | tail -c 15000)
fi

level=notice
[ "$outcome" = "failure" ] && level=error

i=1
while [ -n "$body" ] && [ $i -le 9 ]; do
  chunk=${body:0:3800}
  body=${body:3800}
  chunk=${chunk//'%'/'%25'}
  chunk=${chunk//$'\r'/'%0D'}
  chunk=${chunk//$'\n'/'%0A'}
  echo "::$level title=$title ($i)::$chunk"
  i=$((i + 1))
done
