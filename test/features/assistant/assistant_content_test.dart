// test/features/assistant/assistant_content_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/assistant/data/assistant_content.dart';
import 'package:hesabi/features/assistant/domain/entities/assistant_entry.dart';

void main() {
  group('assistantEntries', () {
    test('every entry has a question and an answer', () {
      for (final AssistantEntry entry in assistantEntries) {
        expect(entry.question.trim(), isNotEmpty, reason: entry.id);
        expect(entry.answer.trim(), isNotEmpty, reason: entry.id);
      }
    });

    test('ids are unique', () {
      final Set<String> ids = <String>{};
      for (final AssistantEntry entry in assistantEntries) {
        expect(ids.add(entry.id), isTrue, reason: 'مكرر: ${entry.id}');
      }
    });

    test('every category the user asked for has answers', () {
      for (final AssistantCategory category in AssistantCategory.values) {
        final int count = assistantEntries
            .where((AssistantEntry entry) => entry.category == category)
            .length;
        expect(
          count,
          greaterThanOrEqualTo(3),
          reason: '${category.label} فيها $count سؤال بس',
        );
      }
    });

    test('questions are phrased as questions, not as a manual', () {
      for (final AssistantEntry entry in assistantEntries) {
        expect(
          entry.question,
          anyOf(endsWith('؟'), contains('إيه'), contains('إزاي'), contains('ينفع')),
          reason: entry.id,
        );
      }
    });
  });

  group('filterAssistantEntries', () {
    test('an empty query returns everything', () {
      expect(filterAssistantEntries().length, assistantEntries.length);
    });

    test('a category keeps only its own entries', () {
      final List<AssistantEntry> results =
          filterAssistantEntries(category: AssistantCategory.backup);
      expect(results, isNotEmpty);
      expect(
        results.every(
          (AssistantEntry entry) => entry.category == AssistantCategory.backup,
        ),
        isTrue,
      );
    });

    test('searching finds the answer text, not just the question', () {
      final List<AssistantEntry> results =
          filterAssistantEntries(query: 'بلوتوث');
      expect(
        results.map((AssistantEntry entry) => entry.id),
        contains('set-printer'),
      );
    });

    test('searching ignores diacritics and letter forms', () {
      final List<AssistantEntry> withDiacritics =
          filterAssistantEntries(query: 'أحوّل');
      final List<AssistantEntry> plain =
          filterAssistantEntries(query: 'احول');
      expect(plain, isNotEmpty);
      expect(
        plain.map((AssistantEntry entry) => entry.id),
        withDiacritics.map((AssistantEntry entry) => entry.id),
      );
      expect(
        plain.map((AssistantEntry entry) => entry.id),
        contains('stk-transfer'),
      );
    });

    test('every word has to match', () {
      final List<AssistantEntry> results =
          filterAssistantEntries(query: 'وردية قفل');
      expect(results, isNotEmpty);
      for (final AssistantEntry entry in results) {
        final String text = '${entry.question} ${entry.answer}';
        expect(text.contains('وردية'), isTrue, reason: entry.id);
        expect(text.contains('قفل'), isTrue, reason: entry.id);
      }
    });

    test('a query with no match returns nothing', () {
      expect(filterAssistantEntries(query: 'زززززز'), isEmpty);
    });

    test('search and category work together', () {
      final List<AssistantEntry> results = filterAssistantEntries(
        query: 'رصيد',
        category: AssistantCategory.invoices,
      );
      expect(results, isNotEmpty);
      expect(
        results.every(
          (AssistantEntry entry) =>
              entry.category == AssistantCategory.invoices,
        ),
        isTrue,
      );
    });
  });
}
