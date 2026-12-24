import 'package:diacritic/diacritic.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:purevideo/core/utils/ad_blocker.dart';
import 'package:purevideo/data/repositories/video_source_repository.dart';

/// Resolves clean `https://vidsrc.sh/embed/...` player URLs from `vidsrc.ca`
/// without ever loading `vidsrc.ca` pages or their ad scripts in the player.
class VidSrcService {
  static final VidSrcService _instance = VidSrcService._internal();
  factory VidSrcService() => _instance;

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 7),
      receiveTimeout: const Duration(seconds: 7),
      followRedirects: true,
      maxRedirects: 4,
      headers: const {
        'User-Agent':
            'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
        'Accept':
            'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        'Accept-Language': 'en-US,en;q=0.9,pl;q=0.8',
      },
    ),
  );

  // In-memory cache: normalized title + type -> clean embed/IMDb id
  static final Map<String, String> _imdbIdCache = {};

  static final RegExp _embedMovieRe = RegExp(
    r'https?://(?:www\.)?vidsrc\.sh/embed/movie/([a-zA-Z0-9]+)',
    caseSensitive: false,
  );
  static final RegExp _embedTvRe = RegExp(
    r'https?://(?:www\.)?vidsrc\.sh/embed/tv/([a-zA-Z0-9]+)/\d+/\d+',
    caseSensitive: false,
  );
  static final RegExp _imdbRe = RegExp(r'\b(tt\d{6,10})\b');

  VidSrcService._internal();

  static String _normalizeTitle(String raw) {
    final ascii = removeDiacritics(raw).toLowerCase();
    return ascii
        .replaceAll(RegExp(r'\(\d{4}\)'), ' ')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  static bool _titlesMatchStrictly(String candidate, String target) {
    final a = _normalizeTitle(candidate);
    final b = _normalizeTitle(target);
    if (a.isEmpty || b.isEmpty) return false;
    if (a == b) return true;
    final cleanA = a.replaceFirst(RegExp(r'^the\s+'), '');
    final cleanB = b.replaceFirst(RegExp(r'^the\s+'), '');
    return cleanA.isNotEmpty && cleanA == cleanB;
  }

  Future<String?> _fetchHtml(String url) async {
    try {
      final res = await _dio.get<String>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          validateStatus: (s) => s != null && s >= 200 && s < 400,
        ),
      );
      return res.data;
    } catch (e) {
      debugPrint('[VidSrcService] fetch failed for $url: $e');
      return null;
    }
  }

  /// Searches `vidsrc.ca` and returns a clean `VidSrc.ca (Web)` [VideoSource]
  /// pointing straight to `https://vidsrc.sh/embed/...`, or null if not found.
  Future<VideoSource?> findSource({
    required String title,
    String? originalTitle,
    required bool isSeries,
    int? season,
    int? episode,
  }) async {
    try {
      final candidates = <String>[
        if (originalTitle != null && originalTitle.trim().isNotEmpty)
          originalTitle.trim(),
        if (title.trim().isNotEmpty) title.trim(),
      ];
      if (candidates.isEmpty) return null;

      final isEp = isSeries && season != null && episode != null;
      final cacheKey =
          '${_normalizeTitle(candidates.first)}:${isEp ? "tv" : "movie"}';

      final cachedId = _imdbIdCache[cacheKey];
      if (cachedId != null && cachedId.isNotEmpty) {
        final embedUrl = isEp
            ? 'https://vidsrc.sh/embed/tv/$cachedId/$season/$episode'
            : 'https://vidsrc.sh/embed/movie/$cachedId';
        if (!AdBlocker.isAdOrTrackerUrl(embedUrl)) {
          return VideoSource(
            url: embedUrl,
            lang: 'EN / Napisy',
            quality: '1080p',
            host: 'VidSrc.ca (Web)',
            headers: const {'Referer': 'https://vidsrc.ca/'},
          );
        }
      }

      // Ultra-fast path: resolve IMDb ID via Cinemeta (~50ms) before scraping vidsrc.ca
      final mediaType = isEp ? 'series' : 'movie';
      for (final query in candidates) {
        try {
          final encoded = Uri.encodeComponent(query);
          final cmRes = await _dio.get<Map<String, dynamic>>(
            'https://v3-cinemeta.strem.io/catalog/$mediaType/top/search=$encoded.json',
            options: Options(
              sendTimeout: const Duration(milliseconds: 2500),
              receiveTimeout: const Duration(milliseconds: 2500),
              responseType: ResponseType.json,
              validateStatus: (s) => s != null && s >= 200 && s < 400,
            ),
          );
          final metas = (cmRes.data?['metas'] as List<dynamic>?) ?? const [];
          for (final raw in metas) {
            if (raw is! Map) continue;
            final id = raw['id']?.toString() ?? '';
            if (!RegExp(r'^tt\d{6,10}$').hasMatch(id)) continue;
            final embedUrl = isEp
                ? 'https://vidsrc.sh/embed/tv/$id/$season/$episode'
                : 'https://vidsrc.sh/embed/movie/$id';
            if (!AdBlocker.isAdOrTrackerUrl(embedUrl)) {
              _imdbIdCache[cacheKey] = id;
              return VideoSource(
                url: embedUrl,
                lang: 'EN / Napisy',
                quality: '1080p',
                host: 'VidSrc.ca (Web)',
                headers: const {'Referer': 'https://vidsrc.ca/'},
              );
            }
          }
        } catch (e) {
          debugPrint('[VidSrcService] cinemeta lookup failed: $e');
        }
      }

      final seenQueries = <String>{};
      for (final query in candidates) {
        final normQ = _normalizeTitle(query);
        if (normQ.isEmpty || !seenQueries.add(normQ)) continue;

        final searchUrl =
            'https://vidsrc.ca/?s=${Uri.encodeQueryComponent(query)}';
        final searchHtml = await _fetchHtml(searchUrl);
        if (searchHtml == null || searchHtml.isEmpty) continue;

        final doc = html_parser.parse(searchHtml);
        final links = doc.querySelectorAll('a.vedey-card-link');
        String? matchedHref;

        for (final el in links) {
          final href = el.attributes['href'] ?? '';
          if (href.isEmpty) continue;
          final isShowLink = href.contains('/tv-shows/');
          final isMovieLink = href.contains('/movies/');
          if (isEp && !isShowLink) continue;
          if (!isEp && !isMovieLink) continue;

          final rawLabel = (el.attributes['aria-label'] ?? el.text)
              .replaceFirst(RegExp(r'^watch\s+', caseSensitive: false), '')
              .trim();

          final matchesAny = candidates.any(
            (cand) => _titlesMatchStrictly(rawLabel, cand),
          );
          if (matchesAny) {
            matchedHref = href;
            break;
          }
        }

        if (matchedHref == null) continue;
        final pageHtml = await _fetchHtml(matchedHref);
        if (pageHtml == null || pageHtml.isEmpty) continue;

        String? extractedId;
        String? embedUrl;

        if (isEp) {
          final sPad = season.toString().padLeft(2, '0');
          final ePad = episode.toString().padLeft(2, '0');
          final epRegex = RegExp(
            'href="(https://vidsrc\\.ca/episode/(?:s0*${season}e0*$episode|season-$season-episode-$episode|s${sPad}e$ePad)[^"]*)"',
            caseSensitive: false,
          );
          final epPageUrl = epRegex.firstMatch(pageHtml)?.group(1) ??
              RegExp(r'href="(https://vidsrc\.ca/episode/[^"]+)"',
                      caseSensitive: false)
                  .firstMatch(pageHtml)
                  ?.group(1);

          final targetHtml = epPageUrl != null
              ? (await _fetchHtml(epPageUrl) ?? pageHtml)
              : pageHtml;

          extractedId = _embedTvRe.firstMatch(targetHtml)?.group(1) ??
              _imdbRe.firstMatch(targetHtml)?.group(1) ??
              _imdbRe.firstMatch(pageHtml)?.group(1);

          if (extractedId != null && extractedId.isNotEmpty) {
            embedUrl =
                'https://vidsrc.sh/embed/tv/$extractedId/$season/$episode';
          }
        } else {
          extractedId = _embedMovieRe.firstMatch(pageHtml)?.group(1) ??
              _imdbRe.firstMatch(pageHtml)?.group(1);

          if (extractedId != null && extractedId.isNotEmpty) {
            embedUrl = 'https://vidsrc.sh/embed/movie/$extractedId';
          }
        }

        if (extractedId != null &&
            embedUrl != null &&
            !AdBlocker.isAdOrTrackerUrl(embedUrl)) {
          _imdbIdCache[cacheKey] = extractedId;
          return VideoSource(
            url: embedUrl,
            lang: 'EN / Napisy',
            quality: '1080p',
            host: 'VidSrc.ca (Web)',
            headers: const {'Referer': 'https://vidsrc.ca/'},
          );
        }
      }
    } catch (e) {
      debugPrint('[VidSrcService] findSource error: $e');
    }
    return null;
  }
}
