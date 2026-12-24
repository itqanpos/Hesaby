#!/usr/bin/env bash
# ============================================================================
# ci/dump-schema.sh — بيعمل snapshot من schema الـpublic من قاعدة حقيقية
#                     عشان job الـ"Schema dump + guard test" يبني قاعدة نضيفة
#                     منه بدل ما يعيد تشغيل 290 ميجريشن (110 منهم بيفشلوا).
#
# التشغيل (من غير أي كتابة على القاعدة):
#   DATABASE_URL='postgresql://...' bash ci/dump-schema.sh
#
# ملاحظات:
#   * محتاج pg_dump 17 (نفس مايجور السيرفر 17.6) — pg_dump 14 بيرفض يتصل.
#   * السكربت read-only بالكامل: --schema-only، مفيش داتا ولا كتابة.
#   * بعد التوليد بيتشال منه \restrict / \unrestrict (أمر psql جديد بيتكسر
#     على عملاء أقدم) وبيتحوّل CREATE SCHEMA public لـIF NOT EXISTS عشان
#     يقدر يتطبق على قاعدة الـservice container اللي فيها public أصلاً.
# ============================================================================
set -euo pipefail

: "${DATABASE_URL:?DATABASE_URL مطلوب}"
out="$(dirname "$0")/schema/public_schema.sql"

pg_dump "$DATABASE_URL" \
  --schema-only \
  --schema=public \
  --no-owner \
  --no-privileges \
  --no-comments \
  --no-security-labels \
  -f "$out.tmp"

sed -i '/^\\restrict /d;/^\\unrestrict /d' "$out.tmp"
sed -i 's/^CREATE SCHEMA public;$/CREATE SCHEMA IF NOT EXISTS public;/' "$out.tmp"
mv "$out.tmp" "$out"

echo "كتبت $out ($(wc -l < "$out") سطر)"
