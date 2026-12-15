// lib/core/network/paged_fetch.dart

/// Reads every row of a PostgREST query, not just the first page.
///
/// PostgREST answers a single request with at most `max-rows` rows (1000 by
/// default on Supabase). A query written without `.range()` therefore looks
/// like it returns everything and quietly returns the first 1000 — the customer
/// statement summed those and showed a balance that ignored every later row.
///
/// [fetchPage] must build a **fresh** query for each call: a PostgREST filter
/// builder is consumed once, and reusing it throws or returns the first page
/// again. It must also order by something stable (a unique column last), or a
/// row can appear on two pages while another is skipped.
library;

/// How many rows one request asks for. Below Supabase's default `max-rows`
/// (1000) so the page is never silently cut short.
const int defaultPageSize = 500;

Future<List<Map<String, dynamic>>> pageAll(
  Future<List<Map<String, dynamic>>> Function(int from, int to) fetchPage, {
  int pageSize = defaultPageSize,
}) async {
  if (pageSize <= 0) {
    throw ArgumentError.value(pageSize, 'pageSize', 'must be positive');
  }

  final List<Map<String, dynamic>> all = <Map<String, dynamic>>[];
  int from = 0;
  while (true) {
    final List<Map<String, dynamic>> rows =
        await fetchPage(from, from + pageSize - 1);
    all.addAll(rows);
    if (rows.length < pageSize) break;
    from += pageSize;
  }
  return all;
}
