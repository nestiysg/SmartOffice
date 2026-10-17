import '../api/api_client.dart';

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

/// Cloud-saved Offices (`api/workplaces.php`), shared with the website.
class OfficeApi {
  OfficeApi(this.api);
  final ApiClient api;

  Future<List<OfficeSummary>> list() async {
    final res = await api.get('workplaces', 'list');
    return (res['workplaces'] as List? ?? const []).whereType<Map>().map((m) => OfficeSummary.fromJson(m.cast<String, dynamic>())).toList();
  }

  Future<LoadedOffice> get(String id) async {
    final res = await api.get('workplaces', 'get', query: {'id': id});
    final wp = (res['workplace'] as Map).cast<String, dynamic>();
    if (wp['items'] is! List) wp['items'] = <dynamic>[];
    return LoadedOffice(wp, (res['updatedAt'] as num?)?.toInt());
  }

  /// Saves the whole Office. With [baseUpdatedAt] the server refuses (409
  /// `conflict`) if someone saved it elsewhere since; pass null to overwrite.
  Future<SaveResult> save(Map<String, dynamic> office, {int? baseUpdatedAt}) async {
    final res = await api.post('workplaces', 'save', {'workplace': office, 'baseUpdatedAt': ?baseUpdatedAt});
    return SaveResult((res['updatedAt'] as num).toInt(), (res['plan'] as Map?)?.cast<String, dynamic>());
  }

  Future<Map<String, dynamic>?> delete(String id) async {
    final res = await api.post('workplaces', 'delete', {'id': id});
    return (res['plan'] as Map?)?.cast<String, dynamic>();
  }
}
