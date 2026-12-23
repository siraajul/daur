import 'diet.dart' show diet;
import 'l10n.dart' as l10n;
import 'foods.dart' show foods;
import 'plan.dart' show MealOption;

/// Dau's collection: the fish and the fruit of a Bangladeshi year, found by eating them. Each counts
/// once however much was eaten, and keep-rare foods never do: it rewards variety, not more food.
class Find {
  final String id, name, bn;
  final bool fish; // otherwise a fruit
  final List<String> words; // how it's typed in English, Banglish and Bangla; two words = a phrase
  final String food; // its plainest dish in the food list (foods.dart)
  final (int, int)? season; // first and last month, when it can't be had all year
  const Find(this.id, this.name, this.bn, this.words, this.food, {this.fish = false, this.season});

  /// As shown: its Bangla name in Bangla.
  String get label => l10n.bn ? bn : name;

  bool inSeason(int month) => season == null || (month >= season!.$1 && month <= season!.$2);
}

const finds = [
  Find('rui', 'Rui', 'রুই', ['rui', 'rohu', 'রুই'], 'Rui curry / jhol', fish: true),
  Find('katla', 'Katla', 'কাতলা', ['katla', 'catla', 'কাতলা'], 'Katla curry', fish: true),
  Find('tilapia', 'Tilapia', 'তেলাপিয়া', ['tilapia', 'telapia', 'তেলাপিয়া'], 'Tilapia curry / fry', fish: true),
  Find('pangas', 'Pangas', 'পাঙ্গাস', ['pangas', 'pangash', 'পাঙ্গাস', 'পাঙাশ'], 'Pangas curry', fish: true),
  Find('koi', 'Koi', 'কই', ['koi', 'কই', 'কৈ'], 'Koi curry / bhuna', fish: true),
  Find('pabda', 'Pabda', 'পাবদা', ['pabda', 'পাবদা'], 'Pabda jhol', fish: true),
  Find('ilish', 'Ilish', 'ইলিশ', ['ilish', 'hilsa', 'ইলিশ'], 'Ilish curry / jhol', fish: true),
  Find(
    'chingri',
    'Chingri',
    'চিংড়ি',
    ['chingri', 'shrimp', 'shrimps', 'prawn', 'prawns', 'golda', 'bagda', 'চিংড়ি'],
    'Chingri bhuna (small prawn)',
    fish: true,
  ),
  Find('shing', 'Shing', 'শিং', ['shing', 'শিং'], 'Shing mach jhol', fish: true),
  Find('magur', 'Magur', 'মাগুর', ['magur', 'মাগুর'], 'Magur mach curry', fish: true),
  Find(
    'choto',
    'Choto mach',
    'ছোট মাছ',
    ['choto mach', 'small fish', 'ছোট মাছ', 'kachki', 'mola', 'puti', 'কাচকি', 'মলা', 'পুঁটি'],
    'Choto mach chorchori (small fish)',
    fish: true,
  ),
  Find('shutki', 'Shutki', 'শুঁটকি', ['shutki', 'শুঁটকি', 'শুটকি'], 'Shutki bhuna / curry', fish: true),
  Find('kola', 'Kola', 'কলা', ['kola', 'banana', 'bananas', 'কলা'], 'Chompa / deshi kola (small banana)'),
  Find('peyara', 'Peyara', 'পেয়ারা', ['peyara', 'guava', 'guavas', 'পেয়ারা'], 'Peyara (guava)'),
  Find('apple', 'Apple', 'আপেল', ['apple', 'apples', 'আপেল'], 'Apple'),
  Find('pepe', 'Pepe', 'পেঁপে', ['pepe', 'papaya', 'পেঁপে'], 'Papaya (pepe)'),
  Find('khejur', 'Khejur', 'খেজুর', ['khejur', 'date', 'dates', 'খেজুর'], 'Dates (khejur, dried)'),
  Find('komola', 'Komola', 'কমলা', ['komola', 'orange', 'oranges', 'কমলা'], 'Orange (komola)'),
  Find('malta', 'Malta', 'মাল্টা', ['malta', 'মাল্টা'], 'Malta'),
  Find('angur', 'Angur', 'আঙুর', ['angur', 'grape', 'grapes', 'আঙুর', 'আঙ্গুর'], 'Grapes (angur)'),
  Find('anaros', 'Anaros', 'আনারস', ['anaros', 'pineapple', 'আনারস'], 'Pineapple (anaros)'),
  Find('tormuj', 'Tormuj', 'তরমুজ', ['tormuj', 'watermelon', 'তরমুজ'], 'Watermelon (tormuj)', season: (3, 5)),
  Find('litchi', 'Litchi', 'লিচু', ['litchi', 'lychee', 'lichu', 'লিচু'], 'Litchi', season: (5, 6)),
  Find('aam', 'Aam', 'আম', ['aam', 'mango', 'mangoes', 'mangos', 'আম'], 'Mango (aam)', season: (5, 8)),
  Find('kathal', 'Kathal', 'কাঁঠাল', ['kathal', 'jackfruit', 'কাঁঠাল'], 'Jackfruit (kathal)', season: (6, 8)),
];

Find findById(String id) => finds.firstWhere((f) => f.id == id);
Iterable<Find> findSet({required bool fish}) => finds.where((f) => f.fish == fish);

/// The ones there are to find: a vegetarian isn't waiting on fish, but keeps those already found.
List<Find> findsFor(Map<String, String> found) => [
  for (final f in finds)
    if (!f.fish || diet != 'vegetarian' || found.containsKey(f.id)) f,
];

/// Drinks, sweets and snacks named after a fruit aren't the fruit.
const _not = {
  'juice', 'shake', 'milkshake', 'smoothie', 'lassi', 'sharbat', 'cola', 'coca', 'jam', 'jelly', 'pie', 'cake', //
  'ice', 'icecream', 'candy', 'chocolate', 'biscuit', 'biscuits', 'chips', 'sauce', 'pickle', 'achar', 'জুস', 'আচার',
};
const _fishWords = {'fish', 'mach', 'maach', 'মাছ', 'মাছের'};
final _split = RegExp(r'[^\p{L}\p{M}]+', unicode: true);

/// Bangla letters with a dot below can be typed as one character or two: always two here.
String plainText(String s) => s
    .toLowerCase()
    .replaceAll('\u09DC', '\u09A1\u09BC')
    .replaceAll('\u09DD', '\u09A2\u09BC')
    .replaceAll('\u09DF', '\u09AF\u09BC');

final _index = [
  for (final f in finds) (id: f.id, words: {for (final w in f.words) plainText(w)}),
];

/// What a line of text names, in the collection's order.
List<String> findsIn(String text) {
  final plain = plainText(text);
  final words = plain.split(_split).toSet();
  if (words.any(_not.contains)) return const [];
  final spaced = ' ${plain.split(_split).join(' ')}';
  return [
    for (final f in _index)
      if (f.words.any((w) => w.contains(' ') ? spaced.contains(' $w') : words.contains(w))) f.id,
  ];
}

/// What a food that isn't the plan's counts for.
List<String> findsInFood(String name, {required bool rare, required String cat}) =>
    rare || !const {'', 'protein', 'curry/veg', 'fruit'}.contains(cat) ? const [] : findsIn(name);

/// What a planned option counts for, and which fish to ask about when it only says "fish" or gives a
/// choice of them (null = nothing to ask). A line with "or" or "optional" could be anything.
({List<String> found, List<String>? ask}) findsInPlan(MealOption o) {
  final found = <String>{};
  List<String>? ask;
  for (final line in o.items.isEmpty ? [o.name] : o.items) {
    final words = plainText(line).split(_split).toSet();
    if (words.intersection(const {'or', 'optional', 'বা', 'অথবা'}).isNotEmpty) continue;
    final all = findsIn(line);
    if (all.length == 1) {
      found.add(all.first);
    } else if (words.any(_fishWords.contains)) {
      ask = [
        for (final id in all)
          if (findById(id).fish) id,
      ];
    }
  }
  return (found: found.toList(), ask: ask);
}

/// Foods remembered by name only (the recent list): what they'd have counted for.
Iterable<String> findsInNames(Iterable<String> names) => [
  for (final n in names)
    for (final f in foods.where((f) => f.name == n)) ...findsInFood(f.name, rare: f.rare, cat: f.cat),
];
