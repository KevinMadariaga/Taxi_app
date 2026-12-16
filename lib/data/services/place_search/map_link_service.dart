import 'package:http/http.dart' as http;
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// Coordenadas de un texto pegado por el usuario: un par "lat,lng"
/// direct, un link `google.com/maps/@lat,lng` (place o dir), o un link corto
/// `maps.app.goo.gl` (sigue el redirect — y si hace falta, el HTML de destino
/// — hasta encontrar coordenadas).
class MapLinkService {
  const MapLinkService();

  static final RegExp _latLngReg = RegExp(r'(-?\d+\.\d+)\s*,\s*(-?\d+\.\d+)');
  static final RegExp _urlReg = RegExp(r'(https?://[^\s]+)');
  static final RegExp _atReg = RegExp(r'@(-?\d+\.\d+),(-?\d+\.\d+)(?:,|z)');

  Future<Coordinates?> positionFrom(String text) async {
    final direct = _pair(text, _latLngReg);
    if (direct != null) return direct;

    final rawUrl = (_urlReg.firstMatch(text)?.group(1) ?? text).trim();
    if (rawUrl.isNotEmpty && rawUrl.contains('google.com/maps')) {
      final fromAt = _fromMapsUrl(rawUrl);
      if (fromAt != null) return fromAt;
    }

    return _followShortLink(rawUrl);
  }

  Coordinates? _pair(String text, RegExp reg, {bool preferSecond = true}) {
    final matches = reg.allMatches(text).toList();
    if (matches.isEmpty) return null;
    final selected = (preferSecond && matches.length >= 2)
        ? matches[1]
        : matches[0];
    final lat = double.tryParse(selected.group(1) ?? '');
    final lng = double.tryParse(selected.group(2) ?? '');
    if (lat == null || lng == null) return null;
    return Coordinates(lat, lng);
  }

  Coordinates? _fromMapsUrl(String rawUrl) {
    final atMatches = _atReg.allMatches(rawUrl).toList();
    if (atMatches.isEmpty) return null;

    final RegExpMatch m;
    if (rawUrl.contains('/place/')) {
      m = atMatches[0];
    } else if (rawUrl.contains('/dir/')) {
      m = atMatches.length > 1 ? atMatches[1] : atMatches[0];
    } else {
      m = atMatches[0];
    }
    final lat = double.tryParse(m.group(1) ?? '');
    final lng = double.tryParse(m.group(2) ?? '');
    if (lat == null || lng == null) return null;
    return Coordinates(lat, lng);
  }

  Future<Coordinates?> _followShortLink(String rawUrl) async {
    if (rawUrl.isEmpty) return null;

    Uri uri;
    try {
      uri = Uri.parse(rawUrl);
    } catch (_) {
      return null;
    }
    if (!uri.hasScheme) {
      try {
        uri = Uri.parse('https://$rawUrl');
      } catch (_) {
        return null;
      }
    }

    final client = http.Client();
    try {
      final isShortGoogleMaps = uri.host.contains('maps.app.goo.gl');
      String target;
      if (isShortGoogleMaps) {
        final req = http.Request('GET', uri)
          ..followRedirects = false
          ..maxRedirects = 1
          ..headers['User-Agent'] =
              'Mozilla/5.0 (Flutter Ride; +https://example.com)';
        final resp = await client.send(req).timeout(const Duration(seconds: 6));
        target = resp.headers['location'] ?? '';
        if (target.isEmpty) {
          target = await resp.stream.bytesToString();
        }
      } else {
        target = uri.toString();
      }
      if (target.isEmpty) return null;

      final direct = _pair(target, _latLngReg);
      if (direct != null) return direct;

      if (isShortGoogleMaps) {
        try {
          final resp2 = await client
              .get(Uri.parse(target))
              .timeout(const Duration(seconds: 6));
          final fromHtml = _pair(resp2.body, _latLngReg);
          if (fromHtml != null) return fromHtml;
        } catch (e, st) {
          ErrorReporter.report(e, st, reason: 'MapLinkService');
        }
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }
}
