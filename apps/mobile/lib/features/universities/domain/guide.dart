/// The university admission guide as course-service serves it (`GET /api/v1/guide`, F074, docs/API_Design.md), the
/// admission routine built from it, and the list's search and filters (F076, FR-21). Pure Dart: no Flutter imports.
///
/// Parsing is defensive (Rule I, "the app must ignore unknown fields"): unknown fields are ignored, an optional section
/// that doesn't parse is left out (shown as "not yet collected"), and a university without the fields every page needs
/// is skipped. Only a response that isn't a guide at all is an error.
library;

/// A response that isn't a guide (no `universities` list).
final class GuideShapeError implements Exception {
  const GuideShapeError(this.what);

  final String what;

  @override
  String toString() => 'GuideShapeError($what)';
}

/// `{"en": "...", "bn": "..."}`.
class GuideText {
  const GuideText(this.en, this.bn);

  final String en;
  final String bn;

  /// In [languageCode] (`bn`, anything else → English).
  String of(String languageCode) => languageCode == 'bn' ? bn : en;

  static GuideText? parse(Object? json) {
    if (json is Map && json['en'] is String && json['bn'] is String) {
      final (en, bn) = ((json['en'] as String).trim(), (json['bn'] as String).trim());
      if (en.isNotEmpty && bn.isNotEmpty) return GuideText(en, bn);
    }
    return null;
  }
}

/// A calendar date with no time or zone (`2026-12-12`): exam days and application windows are dates in Bangladesh.
class GuideDate implements Comparable<GuideDate> {
  const GuideDate(this.year, this.month, this.day);

  factory GuideDate.of(DateTime time) => GuideDate(time.year, time.month, time.day);

  final int year;
  final int month;
  final int day;

  static final _pattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  static GuideDate? parse(Object? json) {
    if (json is! String) return null;
    final m = _pattern.firstMatch(json);
    if (m == null) return null;
    final (y, mo, d) = (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    final check = DateTime.utc(y, mo, d);
    if (check.year != y || check.month != mo || check.day != d) return null; // 2026-02-30
    return GuideDate(y, mo, d);
  }

  int get _key => year * 10000 + month * 100 + day;

  @override
  int compareTo(GuideDate other) => _key.compareTo(other._key);

  bool operator <(GuideDate other) => _key < other._key;
  bool operator <=(GuideDate other) => _key <= other._key;

  /// Whole days from [from] to this date (negative when it is earlier).
  int daysFrom(GuideDate from) =>
      DateTime.utc(year, month, day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

  DateTime get asDateTime => DateTime(year, month, day);

  @override
  bool operator ==(Object other) => other is GuideDate && other._key == _key;

  @override
  int get hashCode => _key;

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

/// Where a fact comes from and when it was last checked against it (Q-36).
class GuideSource {
  const GuideSource({required this.id, required this.title, required this.url, required this.checked});

  final String id;
  final String title;
  final Uri url;
  final GuideDate checked;

  static GuideSource? parse(Object? json) {
    if (json is! Map) return null;
    final (id, title, url, checked) = (json['id'], json['title'], _url(json['url']), GuideDate.parse(json['checked']));
    if (id is! String || title is! String || title.trim().isEmpty || url == null || checked == null) return null;
    return GuideSource(id: id, title: title.trim(), url: url, checked: checked);
  }
}

enum Ownership { public, private }

enum UniversityCategory { general, scienceTechnology, engineering, agricultural, medical, specialized }

enum AdmissionTest { own, gst, agricultural, engineering, medical, none }

enum Division { barishal, chattogram, dhaka, khulna, mymensingh, rajshahi, rangpur, sylhet }

enum TravelMode { bus, train, launch, air, metro, local }

const _categories = {
  'general': UniversityCategory.general,
  'science_technology': UniversityCategory.scienceTechnology,
  'engineering': UniversityCategory.engineering,
  'agricultural': UniversityCategory.agricultural,
  'medical': UniversityCategory.medical,
  'specialized': UniversityCategory.specialized,
};

T? _enum<T extends Enum>(List<T> values, Object? json) {
  for (final v in values) {
    if (v.name == json) return v;
  }
  return null;
}

Division? _division(Object? json) => json is String ? _enum(Division.values, json.toLowerCase()) : null;

/// Only web links are opened from the guide: http(s) with a host.
Uri? _url(Object? json) {
  if (json is! String) return null;
  final uri = Uri.tryParse(json.trim());
  if (uri == null || !(uri.isScheme('https') || uri.isScheme('http')) || uri.host.isEmpty) return null;
  return uri;
}

int? _int(Object? json, {int min = 0}) => json is int && json >= min ? json : null;

/// The section's source ids that the document lists; null when it names none (then the section is left out).
List<String>? _sourceIds(Object? json, Set<String> known) {
  if (json is! List) return null;
  final ids = [
    for (final id in json)
      if (id is String && known.contains(id)) id,
  ];
  return ids.isEmpty ? null : ids;
}

List<T> _list<T>(Object? json, T? Function(Object?) parse) => [
  if (json is List)
    for (final item in json) ?parse(item),
];

class Helpline {
  const Helpline({required this.label, this.phone, this.email});

  final GuideText label;
  final String? phone;
  final String? email;

  static final _phone = RegExp(r'^\+?[0-9 ()-]{5,24}$');
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static Helpline? parse(Object? json) {
    if (json is! Map) return null;
    final label = GuideText.parse(json['label']);
    final phone = json['phone'] is String && _phone.hasMatch(json['phone'] as String) ? json['phone'] as String : null;
    final email = json['email'] is String && _email.hasMatch(json['email'] as String) ? json['email'] as String : null;
    if (label == null || (phone == null && email == null)) return null;
    return Helpline(label: label, phone: phone, email: email);
  }
}

class Profile {
  const Profile({
    required this.ownership,
    required this.category,
    required this.sources,
    this.admissionTest,
    this.established,
    this.website,
    this.wikipedia,
    this.helplines = const [],
  });

  final Ownership ownership;
  final UniversityCategory category;
  final AdmissionTest? admissionTest;
  final int? established;
  final Uri? website;
  final Uri? wikipedia;
  final List<Helpline> helplines;
  final List<String> sources;

  static Profile? parse(Object? json, Set<String> known) {
    if (json is! Map) return null;
    final ownership = _enum(Ownership.values, json['ownership']);
    final category = _categories[json['category']];
    final sources = _sourceIds(json['sources'], known);
    if (ownership == null || category == null || sources == null) return null;
    final established = _int(json['established'], min: 1800);
    return Profile(
      ownership: ownership,
      category: category,
      admissionTest: _enum(AdmissionTest.values, json['admission_test']),
      established: established != null && established <= 2100 ? established : null,
      website: _url(json['website']),
      wikipedia: _url(json['wikipedia']),
      helplines: _list(json['helplines'], Helpline.parse),
      sources: sources,
    );
  }
}

class Location {
  const Location({
    required this.division,
    required this.district,
    required this.address,
    required this.lat,
    required this.lng,
    required this.sources,
  });

  final Division division;
  final String district;
  final GuideText address;
  final double lat;
  final double lng;
  final List<String> sources;

  static Location? parse(Object? json, Set<String> known) {
    if (json is! Map) return null;
    final division = _division(json['division']);
    final district = json['district'];
    final address = GuideText.parse(json['address']);
    final (lat, lng) = (json['lat'], json['lng']);
    final sources = _sourceIds(json['sources'], known);
    if (division == null || district is! String || address == null || sources == null) return null;
    if (lat is! num || lng is! num) return null;
    // inside Bangladesh, as the schema says: anything else is a broken pin, not a place to send a student
    if (lat < 20.5 || lat > 26.7 || lng < 88.0 || lng > 92.7) return null;
    return Location(
      division: division,
      district: district,
      address: address,
      lat: lat.toDouble(),
      lng: lng.toDouble(),
      sources: sources,
    );
  }
}

/// What the place is like (F126): what it is, what the campus has, and how to get there, each only when the guide says.
class Campus {
  const Campus({required this.sources, this.intro, this.facilities, this.directions});

  final GuideText? intro;
  final GuideText? facilities;
  final GuideText? directions;
  final List<String> sources;

  static Campus? parse(Object? json, Set<String> known) {
    if (json is! Map) return null;
    final sources = _sourceIds(json['sources'], known);
    final campus = Campus(
      intro: GuideText.parse(json['intro']),
      facilities: GuideText.parse(json['facilities']),
      directions: GuideText.parse(json['directions']),
      sources: sources ?? const [],
    );
    final empty = campus.intro == null && campus.facilities == null && campus.directions == null;
    if (sources == null || empty) return null;
    return campus;
  }
}

class AdmissionUnit {
  const AdmissionUnit({
    required this.id,
    required this.name,
    required this.session,
    required this.sources,
    this.seats,
    this.applicationFeeBdt,
    this.applicationOpens,
    this.applicationCloses,
    this.examDate,
    this.examNote,
    this.eligibility,
    this.circular,
  });

  final String id;
  final GuideText name;
  final String session;
  final int? seats;
  final int? applicationFeeBdt;
  final GuideDate? applicationOpens;
  final GuideDate? applicationCloses;
  final GuideDate? examDate;
  final GuideText? examNote;
  final GuideText? eligibility;
  final Uri? circular;
  final List<String> sources;

  static final _session = RegExp(r'^20[0-9]{2}-[0-9]{2}$');

  static AdmissionUnit? parse(Object? json, Set<String> known) {
    if (json is! Map) return null;
    final (id, name, session) = (json['id'], GuideText.parse(json['name']), json['session']);
    final sources = _sourceIds(json['sources'], known);
    if (id is! String || name == null || session is! String || !_session.hasMatch(session) || sources == null) {
      return null;
    }
    var opens = GuideDate.parse(json['application_opens']);
    var closes = GuideDate.parse(json['application_closes']);
    if (opens != null && closes != null && closes < opens) (opens, closes) = (null, null); // a window that can't be
    return AdmissionUnit(
      id: id,
      name: name,
      session: session,
      seats: _int(json['seats'], min: 1),
      applicationFeeBdt: _int(json['application_fee_bdt']),
      applicationOpens: opens,
      applicationCloses: closes,
      examDate: GuideDate.parse(json['exam_date']),
      examNote: GuideText.parse(json['exam_note']),
      eligibility: GuideText.parse(json['eligibility']),
      circular: _url(json['circular_url']),
      sources: sources,
    );
  }
}

class Halls {
  const Halls({required this.sources, this.count, this.capacity, this.note});

  final int? count;
  final int? capacity;
  final GuideText? note;
  final List<String> sources;

  static Halls? parse(Object? json, Set<String> known) {
    if (json is! Map) return null;
    final sources = _sourceIds(json['sources'], known);
    final halls = Halls(
      count: _int(json['count']),
      capacity: _int(json['capacity']),
      note: GuideText.parse(json['note']),
      sources: sources ?? const [],
    );
    if (sources == null || (halls.count == null && halls.capacity == null && halls.note == null)) return null;
    return halls;
  }
}

class Living {
  const Living({required this.note, required this.sources, this.monthlyMinBdt, this.monthlyMaxBdt});

  final int? monthlyMinBdt;
  final int? monthlyMaxBdt;
  final GuideText note;
  final List<String> sources;

  static Living? parse(Object? json, Set<String> known) {
    if (json is! Map) return null;
    final note = GuideText.parse(json['note']);
    final sources = _sourceIds(json['sources'], known);
    if (note == null || sources == null) return null;
    var (min, max) = (_int(json['monthly_bdt_min']), _int(json['monthly_bdt_max']));
    if (min != null && max != null && max < min) (min, max) = (null, null);
    return Living(monthlyMinBdt: min, monthlyMaxBdt: max, note: note, sources: sources);
  }
}

class TravelRoute {
  const TravelRoute({
    required this.mode,
    required this.origin,
    required this.description,
    required this.sources,
    this.costMinBdt,
    this.costMaxBdt,
  });

  final TravelMode mode;
  final GuideText origin;
  final GuideText description;
  final int? costMinBdt;
  final int? costMaxBdt;
  final List<String> sources;

  static TravelRoute? parse(Object? json, Set<String> known) {
    if (json is! Map) return null;
    final mode = _enum(TravelMode.values, json['mode']);
    final (origin, description) = (GuideText.parse(json['origin']), GuideText.parse(json['description']));
    final sources = _sourceIds(json['sources'], known);
    if (mode == null || origin == null || description == null || sources == null) return null;
    var (min, max) = (_int(json['cost_bdt_min']), _int(json['cost_bdt_max']));
    if (min != null && max != null && max < min) (min, max) = (null, null);
    return TravelRoute(
      mode: mode,
      origin: origin,
      description: description,
      costMinBdt: min,
      costMaxBdt: max,
      sources: sources,
    );
  }
}

class Ranking {
  const Ranking({required this.name, required this.year, required this.rank, required this.sources});

  final String name;
  final int year;
  final String rank;
  final List<String> sources;

  static Ranking? parse(Object? json, Set<String> known) {
    if (json is! Map) return null;
    final (name, year, rank) = (json['name'], _int(json['year'], min: 2000), json['rank']);
    final sources = _sourceIds(json['sources'], known);
    if (name is! String || name.trim().isEmpty || year == null || rank is! String || rank.trim().isEmpty) return null;
    if (sources == null) return null;
    return Ranking(name: name.trim(), year: year, rank: rank.trim(), sources: sources);
  }
}

class Departments {
  const Departments({required this.items, required this.sources});

  final List<GuideText> items;
  final List<String> sources;

  static Departments? parse(Object? json, Set<String> known) {
    if (json is! Map) return null;
    final items = _list(json['items'], GuideText.parse);
    final sources = _sourceIds(json['sources'], known);
    if (items.isEmpty || sources == null) return null;
    return Departments(items: items, sources: sources);
  }
}

class University {
  const University({
    required this.id,
    required this.name,
    required this.profile,
    required this.sources,
    this.shortName,
    this.location,
    this.campus,
    this.units = const [],
    this.halls,
    this.departments,
    this.rankings = const [],
    this.transport = const [],
    this.living,
  });

  final String id;
  final GuideText name;

  /// Null when the guide has none (F075 makes it optional).
  final GuideText? shortName;
  final Profile profile;
  final Location? location;
  final Campus? campus;
  final List<AdmissionUnit> units;
  final Halls? halls;
  final Departments? departments;
  final List<Ranking> rankings;
  final List<TravelRoute> transport;
  final Living? living;

  /// Every source the document lists, by id.
  final Map<String, GuideSource> sources;

  static final _id = RegExp(r'^[A-Z][A-Z0-9-]{1,15}$');

  static University? parse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = GuideText.parse(json['name']);
    final sources = {for (final s in _list(json['sources'], GuideSource.parse)) s.id: s};
    if (id is! String || !_id.hasMatch(id) || name == null || sources.isEmpty) return null;
    final known = sources.keys.toSet();
    final profile = Profile.parse(json['profile'], known);
    if (profile == null) return null;
    return University(
      id: id,
      name: name,
      shortName: GuideText.parse(json['short_name']),
      profile: profile,
      location: Location.parse(json['location'], known),
      campus: Campus.parse(json['campus'], known),
      units: _list(json['units'], (u) => AdmissionUnit.parse(u, known)),
      halls: Halls.parse(json['halls'], known),
      departments: Departments.parse(json['departments'], known),
      rankings: _list(json['rankings'], (r) => Ranking.parse(r, known)),
      transport: _list(json['transport'], (r) => TravelRoute.parse(r, known)),
      living: Living.parse(json['living'], known),
      sources: sources,
    );
  }

  /// The sources of a section, in the order it names them.
  List<GuideSource> sourcesOf(List<String> ids) => [for (final id in ids) ?sources[id]];

  /// The short name when there is one and it differs from the name, else null.
  String? shortOf(String languageCode) {
    final short = shortName?.of(languageCode);
    return short == null || short == name.of(languageCode) ? null : short;
  }
}

class Guide {
  const Guide({required this.universities, this.updatedAt});

  /// Sorted by English name.
  final List<University> universities;
  final DateTime? updatedAt;

  /// Parses the body of `GET /api/v1/guide`. Throws [GuideShapeError] only when it has no `universities` list.
  static Guide parse(Object? json) {
    if (json is! Map || json['universities'] is! List) throw const GuideShapeError('guide');
    final seen = <String>{};
    final universities = [
      for (final u in _list(json['universities'] as List, University.parse))
        if (seen.add(u.id)) u, // a repeated id: the first wins
    ]..sort((a, b) => a.name.en.toLowerCase().compareTo(b.name.en.toLowerCase()));
    final updated = json['updated_at'];
    return Guide(universities: universities, updatedAt: updated is String ? DateTime.tryParse(updated) : null);
  }

  University? byId(String id) {
    for (final u in universities) {
      if (u.id == id) return u;
    }
    return null;
  }
}

/// The list's filters (F076): all null = everything.
class GuideFilter {
  const GuideFilter({this.query = '', this.ownership, this.category, this.division});

  final String query;
  final Ownership? ownership;
  final UniversityCategory? category;
  final Division? division;

  bool get isEmpty => query.trim().isEmpty && ownership == null && category == null && division == null;

  GuideFilter copyWith({
    String? query,
    Ownership? Function()? ownership,
    UniversityCategory? Function()? category,
    Division? Function()? division,
  }) => GuideFilter(
    query: query ?? this.query,
    ownership: ownership == null ? this.ownership : ownership(),
    category: category == null ? this.category : category(),
    division: division == null ? this.division : division(),
  );

  /// Case-insensitive search in the English and Bangla name and short name and the code; then the filters. A
  /// university with no location never matches a division filter.
  List<University> apply(List<University> universities) {
    final q = query.trim().toLowerCase();
    return [
      for (final u in universities)
        if ((q.isEmpty || _matches(u, q)) &&
            (ownership == null || u.profile.ownership == ownership) &&
            (category == null || u.profile.category == category) &&
            (division == null || u.location?.division == division))
          u,
    ];
  }

  static bool _matches(University u, String q) =>
      [u.id, u.name.en, u.name.bn, ?u.shortName?.en, ?u.shortName?.bn].any((text) => text.toLowerCase().contains(q));
}

enum RoutineKind { applicationOpens, applicationCloses, exam }

/// One date in the admission routine: a unit's application opening, its last day to apply, or its exam.
class RoutineEntry {
  const RoutineEntry({required this.date, required this.kind, required this.university, required this.unit});

  final GuideDate date;
  final RoutineKind kind;
  final University university;
  final AdmissionUnit unit;
}

/// The admission routine (FR-21): every unit's application opening, last day and exam date from [today] on, by date
/// (then exam before deadline before opening, then university, then unit). An opening already passed is left out:
/// its last day is what matters then.
List<RoutineEntry> admissionRoutine(List<University> universities, GuideDate today) {
  final entries = <RoutineEntry>[
    for (final u in universities)
      for (final unit in u.units) ...[
        if (unit.applicationOpens case final d? when today <= d)
          RoutineEntry(date: d, kind: RoutineKind.applicationOpens, university: u, unit: unit),
        if (unit.applicationCloses case final d? when today <= d)
          RoutineEntry(date: d, kind: RoutineKind.applicationCloses, university: u, unit: unit),
        if (unit.examDate case final d? when today <= d)
          RoutineEntry(date: d, kind: RoutineKind.exam, university: u, unit: unit),
      ],
  ];
  const order = {RoutineKind.exam: 0, RoutineKind.applicationCloses: 1, RoutineKind.applicationOpens: 2};
  entries.sort(
    (a, b) => switch (a.date.compareTo(b.date)) {
      0 => switch (order[a.kind]!.compareTo(order[b.kind]!)) {
        0 => switch (a.university.name.en.compareTo(b.university.name.en)) {
          0 => a.unit.id.compareTo(b.unit.id),
          final c => c,
        },
        final c => c,
      },
      final c => c,
    },
  );
  return entries;
}

/// Whether the unit's application window is open on [today] (both ends known and inclusive).
bool applicationOpen(AdmissionUnit unit, GuideDate today) {
  final (opens, closes) = (unit.applicationOpens, unit.applicationCloses);
  return opens != null && closes != null && opens <= today && today <= closes;
}

/// The [routine]'s entries of one day, one kind and one university together, in the routine's order: "DU, applications
/// open, all units" is one line, not six. The GST universities share one test, so its day is one line for all of them
/// (F126), not one for each of the twenty-three.
List<List<RoutineEntry>> routineDays(List<RoutineEntry> routine) {
  final groups = <(GuideDate, RoutineKind, String), List<RoutineEntry>>{};
  for (final e in routine) {
    final whose = e.university.profile.admissionTest == AdmissionTest.gst ? 'gst' : e.university.id;
    groups.putIfAbsent((e.date, e.kind, whose), () => []).add(e);
  }
  return groups.values.toList();
}

/// The exam date of one unit (a student's target), when [universities] have one that hasn't passed on [today].
GuideDate? unitExam(Iterable<University> universities, String universityCode, String unitCode, GuideDate today) {
  final dates = [
    for (final u in universities)
      if (u.id == universityCode)
        for (final unit in u.units)
          if (unit.id == unitCode)
            if (unit.examDate case final date? when today <= date) date,
  ]..sort();
  return dates.firstOrNull;
}
