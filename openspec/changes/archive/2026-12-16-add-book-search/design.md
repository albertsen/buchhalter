# Design

## Context

See proposal.md. Today `BookLookup.run` stops at the first source with matches and `LookupQuery` knows only an ISBN or title and authors. Adding opens `BookEditorSheet`; the scan sheet already presents it over itself.

Findings (read on 2026-12-12):

- DNB SRU: `woe` is the all-words index, `num` the ISBN, `jhr` sortable (`sortby jhr/sort.descending`), 100 records at most; no default order is documented. ([explain](https://services.dnb.de/sru/dnb?version=1.1&operation=explain), [help](https://www.dnb.de/EN/Professionell/Metadatendienste/Datenbezug/SRU/sru_node.html))
- Google Books: plain words in `q` are ANDed, `maxResults` is 40 at most, default order is relevance. ([Using the API](https://developers.google.com/books/docs/v1/using))
- Google branding: attribution and a link per result are required; results must not be reordered, and the example does not intermix them with other sources. ([Branding](https://developers.google.com/books/branding))
- Open Library: `q` is a Solr query; `editions` returns only the best matching edition of each work. ([Search API](https://openlibrary.org/dev/docs/api/search))

## Goals / Non-Goals

**Goals:** one search sheet shared by both apps; the search in the core with tests; the picked edition goes through Complete's merge.

**Non-Goals:** searching as you type, paging past a source's first answer, a list of every translation of a work, changes to Complete, Find Cover or scanning.

## Decisions

1. **`LookupQuery.text(String)`**, built by `LookupQuery.search(_:)`, which returns `.isbn` for a valid ISBN. A new case keeps `BookLookupService.search` as the only request, over a second protocol method.
   - DNB: `woe=<word> and … and mat=books sortby jhr/sort.descending`, words cleaned as today, so CQL syntax typed by the user is dropped.
   - Google: each word percent-encoded, joined by `+`, so `inauthor:` and quotes work.
   - Open Library: `q=<text>`.
   - `LookupMatching` filters nothing for `.text`: the sources decide.
2. **`BookLookup.search(_:)`** asks its services concurrently and returns all their records, source by source, and the failed sources; it throws `noSourceReached` when all fail. Within a source and in the mixed list: `LookupMatching.ordered(_:searching:)`, titles with the words first, then newest, since a full-text hit from this year otherwise outranks the book looked for. Records of different sources are not merged (user's choice after trying it): a merged row hid which sources had found the book and lost the other source's cover.
3. **Sort menu and filter** (user's choice after trying one mixed list): by source (sections, the default) or newest first (mixed), stored as `searchOrder`. The source checkboxes also filter what was found (`BookSearchResults.shown`); a source checked later needs a new search. Newest first intermixes and reorders Google's results, against its branding rules.
4. **The search's own `BookLookup`** comes from `BookSources.lookup(for:)`: the checked sources in Settings order, with the same paced clients and key observer. Thumbnails, cover and synopsis use it too, so a source that is off in Settings but checked here works.
5. **The editor takes a `PickedEdition`** (record and lookup) and runs `LookupModel`'s fill on appear, so banner, highlights, Undo and origin `lookup` come for free. It merges into a draft without the default language or a preset author; an edition without a language keeps none, since the usual language of the library is a wrong guess for it. Synopsis queries come from the record, not the typed text.
6. **`BookSearchSheet`** (shared view) holds a `BookSearchModel` with the phases idle, searching, results and failed, and a generation check like `LookupModel`. It presents the editor over itself, as the scan sheet does.
7. **The source choice** is stored as `searchSources` in UserDefaults; the initial selection is a pure core function.

## Risks / Trade-offs

- [Open Library gives one edition per work] → its rows are fewer; DNB and Google list editions.
- [Only the DNB gives the original language] → the line shows the language alone otherwise.
- [Newest first puts new study guides above the novel in a section] → more words narrow the search.
- [The DNB sort clause is untried] → verify with one real request and record it as a fixture.
- [A search costs one Google Books request of the daily quota] → one per Search, none while typing.
