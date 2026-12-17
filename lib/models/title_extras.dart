typedef TitleCredit = ({String name, String role, String photo});

class TitleExtras {
  final List<TitleCredit> crew;
  const TitleExtras(
      {this.crew = const [],
      this.art,
      this.logo,
      this.country,
      this.language,
      this.spoken,
      this.rating});
  final String? art, logo, country, language, spoken, rating;

  factory TitleExtras.fromTmdb(Map data) {
    String? image(String kind, String? language) {
      for (final entry
          in (data['images']?[kind] as List? ?? const []).whereType<Map>()) {
        final path = entry['file_path'];
        if (entry['iso_639_1'] == language &&
            path is String &&
            path.endsWith(kind == 'logos' ? '.png' : '.jpg')) {
          return 'https://image.tmdb.org/t/p/${kind == 'logos' ? 'w500' : 'w780'}$path';
        }
      }
      return null;
    }

    final languages =
        (data['spoken_languages'] as List? ?? const []).whereType<Map>();
    final original = data['original_language'];
    final countries =
        (data['production_countries'] as List? ?? const []).whereType<Map>();
    String? rating;
    for (final row in ((data['release_dates'] ??
                data['content_ratings'])?['results'] as List? ??
            const [])
        .whereType<Map>()) {
      if (row['iso_3166_1'] != 'US') continue;
      rating = row['rating'] ??
          (row['release_dates'] as List? ?? const [])
              .whereType<Map>()
              .map((r) => r['certification'])
              .whereType<String>()
              .where((s) => s.isNotEmpty)
              .firstOrNull;
    }
    return TitleExtras(
      crew: [
        for (final person
            in (data['created_by'] as List? ?? const []).whereType<Map>())
          _credit(person, 'Creator'),
        for (final person in (data['credits']?['crew'] as List? ?? const [])
            .whereType<Map>()
            .where((p) => p['job'] == 'Director' || p['job'] == 'Screenplay')
            .take(5))
          _credit(person, person['job']),
      ],
      art: image('posters', null),
      logo: image('logos', 'en') ?? image('logos', original),
      country: countries.map((c) => c['name']).whereType<String>().join(', '),
      language: languages
              .where((l) => l['iso_639_1'] == original)
              .firstOrNull?['english_name'] ??
          original?.toString().toUpperCase(),
      spoken: languages
          .map((l) => l['english_name'])
          .whereType<String>()
          .join(', '),
      rating: rating,
    );
  }

  static TitleCredit _credit(Map person, String role) => (
        name: person['name'] ?? '',
        role: role,
        photo: person['profile_path'] == null
            ? ''
            : 'https://image.tmdb.org/t/p/w185${person['profile_path']}',
      );

  factory TitleExtras.fromCinemeta(Map meta) => TitleExtras(
        logo: meta['logo']?.toString(),
        country: meta['country']?.toString(),
        language: meta['language']?.toString(),
        rating: meta['certification']?.toString(),
      );
}
