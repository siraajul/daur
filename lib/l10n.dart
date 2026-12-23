import 'foods.dart' show foods;
import 'l10n_bn.dart';

/// The app's language: 'en' or 'bn'. The Store sets it (it's saved with everything else) and [tr]
/// reads it. It isn't looked up through a BuildContext, because reminders, widgets and Dau's lines
/// need it too.
String lang = 'en';
bool get bn => lang == 'bn';

/// [en] in the app's language, with {0}, {1}… filled from [args]. Food names come from the food list.
/// Text with no translation (an exercise, a food someone typed themselves) comes back as it is.
String tr(String en, [List<Object?> args = const []]) {
  final s = textIn(en, bangla: bn);
  return args.isEmpty ? s : s.replaceAllMapped(_slot, (m) => '${args[int.parse(m[1]!)]}');
}

/// [en] in Bangla or not, whatever the app is in: a mother's page has a switch of its own.
String textIn(String en, {required bool bangla}) => bangla ? words[en] ?? _foods[en] ?? en : en;

final _slot = RegExp(r'\{(\d)\}');
final Map<String, String> _foods = {
  for (final f in foods)
    if (f.bn.isNotEmpty) f.name: f.bn,
};

/// One letter over a day in a week strip; 1 = Monday.
String dayLetter(int weekday) => (bn ? const ['সো', 'ম', 'বু', 'বৃ', 'শু', 'শ', 'র'] : const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])[weekday - 1];

/// A serving as the food list writes it ("1 cup (~150 g)"), in the app's language. In Bangla the
/// words are swapped where they stand; the amounts keep their places.
String portionText(String portion) => !bn
    ? portion
    : portion.replaceAllMapped(_portionWord, (m) => _portions[m[0]!.toLowerCase()] ?? m[0]!);
final _portionWord = RegExp('${_portions.keys.where((k) => k.contains(' ')).join('|')}|[A-Za-z]+', caseSensitive: false);
const _portions = {
  'no sugar': 'চিনি ছাড়া', 'per person': 'জনপ্রতি', 'soft drink': 'কোমল পানীয়', //
  'g': 'গ্রাম', 'ml': 'মিলি', 'piece': 'টুকরা', 'pieces': 'টুকরা', 'cup': 'কাপ', 'cups': 'কাপ', 'plate': 'প্লেট', //
  'bowl': 'বাটি', 'bati': 'বাটি', 'fish': 'মাছ', 'edible': 'খাওয়ার অংশ', 'egg': 'ডিম', 'serving': 'বার', //
  'medium': 'মাঝারি', 'small': 'ছোট', 'big': 'বড়', 'large': 'বড়', 'regular': 'সাধারণ', 'glass': 'গ্লাস', //
  'gravy': 'ঝোল', 'meat': 'মাংস', 'with': 'সঙ্গে', 'cooked': 'রান্না করা', 'dal': 'ডাল', 'slice': 'স্লাইস', //
  'slices': 'স্লাইস', 'scoop': 'স্কুপ', 'paratha': 'পরোটা', 'rice': 'ভাত', 'sabji': 'সবজি', 'thonga': 'ঠোঙা', //
  'pack': 'প্যাকেট', 'roll': 'রোল', 'bone': 'হাড়', 'biscuits': 'বিস্কুট', 'milk': 'দুধ', 'masala': 'মসলা', //
  'ruti': 'রুটি', 'burger': 'বার্গার', 'bottle': 'বোতল', 'curry': 'তরকারি', 'khichuri': 'খিচুড়ি', 'bhuna': 'ভুনা', //
  'fry': 'ভাজা', 'fried': 'ভাজা', 'filling': 'পুর', 'muri': 'মুড়ি', 'chola': 'ছোলা', 'piyaju': 'পিঁয়াজু', //
  'beguni': 'বেগুনি', 'chanachur': 'চানাচুর', 'handful': 'মুঠো', 'shelled': 'খোসা ছাড়া', 'cob': 'মোচা', //
  'kernels': 'দানা', 'dry': 'শুকনা', 'oats': 'ওটস', 'sugar': 'চিনি', 'thick': 'মোটা', 'quarter': 'কোয়ার্টার', //
  'skewer': 'শিক', 'golda': 'গলদা', 'prawn': 'চিংড়ি', 'prawns': 'চিংড়ি', 'dried': 'শুকনা', 'bhaji': 'ভাজি', //
  'tbsp': 'টেবিল চামচ', 'tsp': 'চা চামচ', 'jam': 'জ্যাম', 'omelette': 'অমলেট', 'chira': 'চিড়া', 'doi': 'দই', //
  'gur': 'গুড়', 'inch': 'ইঞ্চি', 'bar': 'বার', 'can': 'ক্যান', 'dab': 'ডাব', 'koa': 'কোয়া', 'bulbs': 'কোয়া', //
  'rui': 'রুই', 'katla': 'কাতলা', 'bhorta': 'ভর্তা', 'set': 'সেট', 'polao': 'পোলাও', 'roast': 'রোস্ট', 'alu': 'আলু', //
  'meat on bone': 'হাড়সহ মাংস', 'thigh': 'রান', 'drum': 'ড্রামস্টিক', 'avg': 'গড়', 'sandwich': 'স্যান্ডউইচ', //
  'triangles': 'কোনা', 'potato': 'আলু', 'chicken': 'মুরগি', 'beef': 'গরু', 'mutton': 'খাসি', 'salad': 'সালাদ', 'of': '',
};

/// What a meal was, as it's saved ("Lau torkari (bottle gourd), 2 × Boiled egg (farm)"), in the
/// app's language. Some names have a comma of their own, so the longest known name wins.
String foodLine(String saved, {bool? bangla}) {
  if (!(bangla ?? bn)) return saved;
  final parts = saved.split(', '), out = <String>[];
  for (var i = 0; i < parts.length;) {
    var next = i + 1;
    var said = parts[i];
    for (var j = parts.length; j > i; j--) {
      final m = _qty.firstMatch(parts.sublist(i, j).join(', '))!;
      final name = textIn(m[2]!, bangla: true);
      if (name == m[2]) continue;
      (said, next) = ('${m[1] ?? ''}$name${m[3] ?? ''}', j);
      break;
    }
    out.add(said);
    i = next;
  }
  return out.join(', ');
}

final _qty = RegExp(r'^([\d.½]+ × )?(.+?)( · [\d.½]+×)?$');

/// A change to a chart or a workout as it's sent ("Lunch: Beef + rice added"), in the reader's
/// language, whichever one the writer uses.
String changeLine(String sent) {
  if (!bn) return sent;
  final at = sent.indexOf(': ');
  if (at < 0) return sent;
  final where = tr(sent.substring(0, at)), what = sent.substring(at + 2);
  if (what == 'note changed') return tr('{0}: note changed', [where]);
  if (what == 'new order') return tr('{0}: new order', [where]);
  for (final done in const ['added', 'changed', 'removed']) {
    if (what.endsWith(' $done')) {
      return tr('{0}: {1} $done', [where, tr(what.substring(0, what.length - done.length - 1))]);
    }
  }
  return '$where: $what';
}
