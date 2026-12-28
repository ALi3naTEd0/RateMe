/// Turns a name into what two services would both write: without capitals,
/// accents or punctuation. It is empty only when there is nothing to compare.
String comparableName(String name) {
  final lower = name.toLowerCase().trim();
  final plain = lower
      .replaceAllMapped(_accented, (letter) => _plain[letter[0]]!)
      // "Don't" and "Dont" are the same; "AC/DC" and "AC DC" too.
      .replaceAll(RegExp("['’‘`´.]"), '')
      .replaceAll(_punctuation, ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  // Some names are all punctuation, such as "!!!".
  return plain.isEmpty ? lower : plain;
}

/// Whatever is not a letter, a digit or a space, in any alphabet.
final _punctuation = RegExp(r'[^\p{L}\p{M}\p{N}\s]', unicode: true);

final _accented = RegExp('[${_plain.keys.join()}]');

final Map<String, String> _plain = {
  for (final MapEntry(key: plain, value: accented) in const {
    'a': 'àáâãäåāăą',
    'ae': 'æ',
    'c': 'çćĉċč',
    'd': 'ďđð',
    'e': 'èéêëēĕėęě',
    'g': 'ĝğġģ',
    'h': 'ĥħ',
    'i': 'ìíîïĩīĭįı',
    'j': 'ĵ',
    'k': 'ķ',
    'l': 'ĺļľŀł',
    'n': 'ñńņňŉ',
    'o': 'òóôõöøōŏő',
    'oe': 'œ',
    'r': 'ŕŗř',
    's': 'śŝşšș',
    'ss': 'ß',
    't': 'ţťŧț',
    'u': 'ùúûüũūŭůűų',
    'w': 'ŵ',
    'y': 'ýÿŷ',
    'z': 'źżž',
  }.entries)
    for (final letter in accented.split('')) letter: plain,
};
