// Which holiday Nestiy (assets/nestiy/holidays/<key>.webp, from brand/nestiy/3d)
// goes with a public holiday, from its English name (Nager.Date).

final _themes = <(String, RegExp)>[
  ('lunar-new-year', _r(r'lunar new year|chinese new year|spring festival|t[eế]t|seollal')),
  ('christmas', _r(r'christmas|xmas|boxing day|st\.? stephen')),
  ('new-year', _r(r"new year|hogmanay|año nuevo")),
  ('deepavali', _r(r'deepavali|diwali')),
  ('eid', _r(r'\beid\b|hari raya|idul|aidil|ramadan|eid al|korban|feast of (the )?sacrifice|islamic new year|muharram|prophet')),
  ('vesak', _r(r'vesak|wesak|buddha')),
  ('easter', _r(r'easter')),
  ('good-friday', _r(r'good friday|holy (thursday|saturday)|maundy')),
  ('mid-autumn', _r(r'mid-autumn|mid autumn|chuseok|moon festival')),
  ('holi', _r(r'\bholi\b')),
  ('thanksgiving', _r(r'thanksgiving')),
  ('labour-day', _r(r'labou?r|workers|may day')),
  (
    'national-day',
    _r(
      r"national|independence|republic|constitution|unification|liberation|freedom|king'?s|queen'?s|sovereign|statehood|australia day|canada day|anzac|memorial|veterans|heroes",
    ),
  ),
];

RegExp _r(String p) => RegExp(p, caseSensitive: false);

/// The holiday's theme key, e.g. "christmas"; "generic" when none fits.
String holidayTheme(String name) {
  for (final (key, re) in _themes) {
    if (re.hasMatch(name)) return key;
  }
  return 'generic';
}

/// The Nestiy picture for a holiday.
String holidayAsset(String name) => 'assets/nestiy/holidays/${holidayTheme(name)}.webp';
