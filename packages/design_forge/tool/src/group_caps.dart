// The two-country designs generalised to any count (M237–M239): the most
// countries each design draws well. Raised as each design learns to draw
// more than two (M238 split designs, M239 heart designs).
const Map<String, int> groupMaxCountries = {
  'curtain_split': 6,
  'diagonal_split': 5,
  'shared_heart': 5,
  'twin_hearts': 6,
  // M251: two stamps per country, so 8 countries is 16 stamps.
  'passport_stamps': 8,
};

/// The pairs every two-country design locks its heroes at (the Lab's
/// default lock pairs).
const List<String> groupLockPairs = [
  'us+co',
  'fr+it',
  'mx+pt',
  'jp+kr',
  'np+ch',
  'id+mc',
];
