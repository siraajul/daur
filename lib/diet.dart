import 'finds.dart' show finds, plainText;
import 'l10n.dart';
import 'plan.dart';

/// What this person eats: 'any', 'pescatarian' (fish, no meat) or 'vegetarian' (neither; eggs and
/// milk stay). The Store sets it, as it does [lang]. The plan and the food lists follow it; what
/// was eaten never changes, and a trainer's chart is marked, not rewritten.
String diet = 'any';
const diets = ['any', 'vegetarian', 'pescatarian'];

/// Its name, and what it leaves out.
String dietName(String d) => switch (d) {
  'vegetarian' => tr('Vegetarian'),
  'pescatarian' => tr('Fish, no meat'),
  _ => tr('Everything'),
};
String dietSub(String d) => switch (d) {
  'vegetarian' => tr('No meat or fish. Eggs and milk stay'),
  'pescatarian' => tr('Fish, eggs and milk, but no meat'),
  _ => tr('Meat, fish, eggs and the rest'),
};

/// Goes by the words in a name, so it's a filter for suggestions, not a check of the ingredients.
bool fits(String text, [String? d]) => switch (d ?? diet) {
  'vegetarian' => !hasMeat(text) && !hasFish(text),
  'pescatarian' => !hasMeat(text),
  _ => true,
};

bool optionFits(MealOption o, [String? d]) => fits('${o.name}. ${o.items.join('. ')}', d);

/// Why it doesn't fit, for a small tag beside it; null when it does.
String? clash(MealOption o, [String? d]) =>
    optionFits(o, d) ? null : tr(hasMeat('${o.name}. ${o.items.join('. ')}') ? 'Has meat' : 'Has fish');

// "duck egg" isn't duck, "গরুর দুধ" isn't beef, and "no meat" has none
final _not = RegExp(
  r'\b(duck|hen|murgir|hasher) (eggs?|dim)\b|\b(gorur|khasir|goat) (dudh|milk)\b|\b(no|without) \w+|'
  '${plainText('(মুরগির|হাঁসের) ডিম|গরুর দুধ')}|\\S+ ${plainText('ছাড়া')}',
);
final _split = RegExp(r'[^\p{L}\p{M}]+', unicode: true);

/// Bangla words end differently as they're used: মাছ, মাছের, মাছটা.
const _endings = ['', 'র', 'ের', 'টা', 'ও', 'ই'];
Set<String> _all(String words) => {
  for (final w in plainText(words).split(RegExp(r'\s+')))
    if (w.isNotEmpty)
      if (w.codeUnitAt(0) < 128) w else for (final e in _endings) '$w$e',
};

final _meat = _all('''
  meat meats chicken chiken murgi murgir murg morog beef gorur goru mutton goat khasi khasir lamb mangsho mangso duck
  turkey pigeon kobutor quail pork ham bacon salami pepperoni keema kima mince liver kolija bhuri kacchi tehari
  nehari nihari haleem halim paya tikka boti chap chaap wings nugget nuggets rezala
  মাংস মুরগি চিকেন মোরগ গরু বিফ খাসি মাটন হাঁস কবুতর কিমা কলিজা ভুঁড়ি কাচ্চি তেহারি নেহারি হালিম পায়া টিক্কা রেজালা''');

/// Made with meat unless the name says otherwise ("veg burger", "egg biryani").
final _usually = _all('''
  biryani biriyani burger pizza roast kebab kabab shawarma momo sausage
  বিরিয়ানি বার্গার পিজ্জা রোস্ট কাবাব শর্মা মোমো সসেজ''');
const _usuallyTwo = ['fried rice', 'thai soup', 'ফ্রাইড রাইস', 'থাই স্যুপ'];
final _instead = _all('''
  veg veggie vegetable vegetables vegetarian vegan niramish sabji egg eggs dim cheese paneer ponir chhana soya soy
  tofu mushroom potato alu সবজি নিরামিষ ডিম পনির ছানা সয়া আলু মাশরুম''');

final _fish = {
  ..._all('''
  fish mach maach machh shrimp prawn prawns tuna salmon sardine sardines mackerel crab kakra squid lobster seafood
  boal bhetki vetki rupchanda pomfret loitta tengra shol taki chitol
  মাছ চিংড়ি টুনা কাঁকড়া বোয়াল ভেটকি রূপচাঁদা লইট্টা টেংরা শোল চিতল'''),
  for (final f in finds)
    if (f.fish)
      for (final w in f.words)
        if (!w.contains(' ')) ..._all(w),
};

Set<String> _words(String text) => plainText(text).replaceAll(_not, ' ').split(_split).toSet();

bool hasMeat(String text) {
  final w = _words(text);
  if (w.any(_meat.contains)) return true;
  final plain = plainText(text);
  return (w.any(_usually.contains) || _usuallyTwo.any((x) => plain.contains(plainText(x)))) && !w.any(_instead.contains);
}

bool hasFish(String text) => _words(text).any(_fish.contains);

// ---- the plan, for each way of eating ----
// Per option: list values (foods.dart) for rice, dal, egg and ruti; soya chunks 172 kcal and 26 g
// protein per 50 g dry, chhana 265 and 18 per 100 g; cooking oil on top.

const _soyaLunch = MealOption(
  'Soya curry + dal',
  [
    '50 g soya chunks, weighed dry',
    '1 cup cooked rice',
    '½ cup thick dal',
    '1.5–2 cups vegetables',
    'Salad: cucumber, tomato, carrot, lemon',
  ],
  640,
  38,
);
const _eggLunch = MealOption(
  'Egg curry + dal',
  [
    '2-egg curry, little oil',
    '1 cup cooked rice',
    '½ cup thick dal',
    '1.5–2 cups vegetables',
    'Salad: cucumber, tomato, carrot, lemon',
  ],
  626,
  28,
);
const _chhanaDinner = MealOption(
  'Chhana + vegetables',
  ['100 g chhana (paneer), little oil', 'Large serving of vegetables', 'Large salad', '1 small atta roti'],
  543,
  26,
);
const _dalDinner = MealOption(
  'Dal + egg',
  ['1 bowl thick dal', '1 boiled egg', 'Large serving of vegetables', '1 small atta roti'],
  512,
  27,
);

/// [menu] (the app's own, not a trainer's) as someone on [d] eats it: what doesn't fit is left out,
/// and lunch and dinner, which lose the most, get dishes of their own. The first is what's suggested.
List<Meal> dietMenu(List<Meal> menu, [String? d]) {
  final to = d ?? diet;
  if (to == 'any') return menu;
  final veg = to == 'vegetarian';
  return [
    for (final m in menu)
      switch ((m.name, [for (final o in m.options) if (optionFits(o, to)) o])) {
        ('Lunch', final kept) => m.withOptions(
          veg ? [_soyaLunch, _eggLunch, ...kept] : [...kept, _eggLunch, _soyaLunch],
          veg ? 'Little oil' : null,
        ),
        ('Dinner', final kept) => m.withOptions(
          veg ? [_chhanaDinner, _dalDinner, ...kept] : [...kept, _dalDinner, _chhanaDinner],
        ),
        (_, final kept) => kept.isEmpty ? m : m.withOptions(kept),
      },
  ];
}

/// What a vegetarian plate leans on, for the food guide.
const vegProtein = ['Eggs', 'Dal', 'Chola', 'Soya', 'Chhana', 'Doi', 'Milk'];
