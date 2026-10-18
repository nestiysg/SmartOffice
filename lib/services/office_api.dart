import 'dart:convert';

import '../api/api_client.dart';
import '../office/office_doc.dart';
import 'plan_rules.dart' show officeBytes;

/// One row of "My Offices" (`workplaces.php?action=list`).
class OfficeSummary {
  OfficeSummary({required this.id, required this.name, required this.itemCount, required this.sizeBytes, required this.updatedAt});

  final String id;
  final String name;
  final int itemCount;
  final int sizeBytes;
  final DateTime updatedAt;

  factory OfficeSummary.fromJson(Map<String, dynamic> j) => OfficeSummary(
    id: j['id'] as String,
    name: j['name'] as String? ?? 'My Office',
    itemCount: (j['itemCount'] as num?)?.toInt() ?? 0,
    sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
    updatedAt: DateTime.fromMillisecondsSinceEpoch((j['updatedAt'] as num?)?.toInt() ?? 0),
  );
}

class LoadedOffice {
  LoadedOffice(this.office, this.serverUpdatedAt);
  final Map<String, dynamic> office;
  final int? serverUpdatedAt;
}

class SaveResult {
  SaveResult(this.updatedAt, this.plan);
  final int updatedAt;
  final Map<String, dynamic>? plan;
}

/// Offices made without an account: kept in memory only, so they are gone
/// when the app closes (unless the person signs in, which uploads them).
class GuestStore {
  GuestStore(this.freeLimits);

  /// The free plan's limits from the website (`billing.php?action=plans`).
  final Map<String, dynamic> freeLimits;
  final Map<String, Map<String, dynamic>> offices = {};
  final Map<String, int> _updated = {};

  /// The free plan with usage counted over these Offices, as the server reports it.
  Map<String, dynamic> planJson() {
    final total = <String, int>{'notes': 0, 'designs': 0, 'minutes': 0, 'calendars': 0, 'bytes': 0};
    final by = <String, Map<String, int>>{};
    offices.forEach((id, o) {
      final c = {...countKinds(o), 'bytes': officeBytes(o)};
      by[id] = c;
      c.forEach((k, v) => total[k] = (total[k] ?? 0) + v);
    });
    return {
      'id': 'free',
      'name': 'Free',
      'paid': false,
      'limits': freeLimits,
      'usage': {...total, 'byWorkplace': by},
    };
  }
}

/// Cloud-saved Offices (`api/workplaces.php`), shared with the website.
/// While [guest] is set (no account), Offices are kept in memory instead.
class OfficeApi {
  OfficeApi(this.api);
  final ApiClient api;
  GuestStore? guest;

  Map<String, dynamic> _copy(Map<String, dynamic> o) => (jsonDecode(jsonEncode(o)) as Map).cast<String, dynamic>();

  Future<List<OfficeSummary>> list() async {
    final g = guest;
    if (g != null) {
      return [
        for (final o in g.offices.values)
          OfficeSummary(
            id: strOf(o['id']),
            name: strOf(o['name']),
            itemCount: officeItems(o).length,
            sizeBytes: officeBytes(o),
            updatedAt: DateTime.fromMillisecondsSinceEpoch(g._updated[strOf(o['id'])] ?? nowMs()),
          ),
      ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    final res = await api.get('workplaces', 'list');
    return (res['workplaces'] as List? ?? const []).whereType<Map>().map((m) => OfficeSummary.fromJson(m.cast<String, dynamic>())).toList();
  }

  Future<LoadedOffice> get(String id) async {
    final g = guest;
    if (g != null) {
      final o = g.offices[id];
      if (o == null) throw ApiException('This Office is no longer here.');
      return LoadedOffice(_copy(o), g._updated[id]);
    }
    final res = await api.get('workplaces', 'get', query: {'id': id});
    final wp = (res['workplace'] as Map).cast<String, dynamic>();
    if (wp['items'] is! List) wp['items'] = <dynamic>[];
    return LoadedOffice(wp, (res['updatedAt'] as num?)?.toInt());
  }

  /// Saves the whole Office. With [baseUpdatedAt] the server refuses (409
  /// `conflict`) if someone saved it elsewhere since; pass null to overwrite.
  Future<SaveResult> save(Map<String, dynamic> office, {int? baseUpdatedAt}) async {
    final g = guest;
    if (g != null) {
      final id = strOf(office['id']);
      g.offices[id] = _copy(office);
      final t = nowMs();
      g._updated[id] = t;
      return SaveResult(t, g.planJson());
    }
    final res = await api.post('workplaces', 'save', {'workplace': office, 'baseUpdatedAt': ?baseUpdatedAt});
    return SaveResult((res['updatedAt'] as num).toInt(), (res['plan'] as Map?)?.cast<String, dynamic>());
  }

  Future<Map<String, dynamic>?> delete(String id) async {
    final g = guest;
    if (g != null) {
      g.offices.remove(id);
      return g.planJson();
    }
    final res = await api.post('workplaces', 'delete', {'id': id});
    return (res['plan'] as Map?)?.cast<String, dynamic>();
  }
}
