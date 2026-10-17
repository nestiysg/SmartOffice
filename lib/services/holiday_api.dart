import 'dart:convert';
import 'dart:io' show Platform;

import 'package:http/http.dart' as http;

class Country {
  const Country(this.code, this.name);
  final String code, name;
}

/// Public holidays from Nager.Date (date.nager.at): free, no key, 100+ countries.
class HolidayApi {
  HolidayApi({http.Client? client}) : _http = client ?? http.Client();
  final http.Client _http;
  static const _base = 'https://date.nager.at/api/v3';

  List<Country>? _countries;

  Future<dynamic> _get(String path) async {
    final http.Response res;
    try {
      res = await _http.get(Uri.parse('$_base$path')).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw const HolidayException('Can’t reach the public holiday service. Check your internet connection.');
    }
    if (res.statusCode == 404) throw const HolidayException('Public holidays aren’t available for that country yet.');
    if (res.statusCode != 200) throw HolidayException('The public holiday service isn’t available right now (error ${res.statusCode}).');
    return jsonDecode(utf8.decode(res.bodyBytes));
  }

  Future<List<Country>> countries() async {
    if (_countries != null) return _countries!;
    final data = await _get('/AvailableCountries');
    final list = [
      for (final c in (data as List).whereType<Map>()) Country(c['countryCode'].toString(), c['name'].toString()),
    ]..sort((a, b) => a.name.compareTo(b.name));
    return _countries = list;
  }

  /// National public holidays in [country] for [year]: [{date, name}].
  Future<List<Map<String, dynamic>>> holidays(String country, int year) async {
    final data = await _get('/PublicHolidays/$year/$country');
    final seen = <String>{};
    return [
      for (final h in (data as List).whereType<Map>())
        // national ones only (regional holidays list the states they apply to)
        if (h['global'] != false && seen.add('${h['date']}|${h['name']}'))
          {'date': h['date'].toString(), 'name': (h['name'] ?? h['localName']).toString(), if (h['localName'] != h['name']) 'local': h['localName'].toString()},
    ];
  }

  /// The phone's country, e.g. "SG" from en_SG, to suggest first.
  static String? deviceCountry() {
    final parts = Platform.localeName.split(RegExp(r'[_\-.]'));
    return parts.length > 1 && parts[1].length == 2 ? parts[1].toUpperCase() : null;
  }
}

class HolidayException implements Exception {
  const HolidayException(this.message);
  final String message;
  @override
  String toString() => message;
}
