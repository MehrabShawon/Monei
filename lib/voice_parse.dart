/// Voice-entry parser (v1.0.8 experiment). Pure Dart, no plugins:
/// turns a spoken sentence into a draft transaction that the user
/// ALWAYS reviews on the prefilled Add screen before saving.
///
/// Examples:
///   "lunch category food expense fifty taka"
///     -> expense, 50, Food, "Lunch"
///   "rickshaw category transportation expense fifty"
///     -> expense, 50, Transportation, "Rickshaw"
///   "salary income received twenty thousand"
///     -> income, 20000, Salary, "Salary"
///   "bazaar khoroch ponchash taka"  (Bangla transliteration)
///     -> expense, 50, (no category), "Bazaar"
library;

class VoiceCategory {
  final String name;
  final String type; // 'income' | 'expense'
  const VoiceCategory(this.name, this.type);
}

class VoiceParse {
  final String raw;
  final double? amount;
  final String type; // 'income' | 'expense'
  final String? categoryName;
  final String? accountName;
  final String description;
  final DateTime? dateTime;
  const VoiceParse({
    required this.raw,
    required this.amount,
    required this.type,
    required this.categoryName,
    required this.accountName,
    required this.description,
    this.dateTime,
  });
  @override
  String toString() =>
      'VoiceParse(amount: $amount, type: $type, category: $categoryName, '
      'account: $accountName, description: "$description")';
}

const _hesitations = {'uh', 'um', 'umm', 'uhh', 'er', 'erm', 'ah', 'hmm', 'mm'};

/// Clean one transcript: drop hesitations and stutter — consecutive
/// duplicate words, and a repeated phrase that the recognizer then
/// completed ("category trans category transportation" keeps only
/// the last, longest attempt).
String cleanTranscript(String s) {
  var words = s
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .split(' ')
      .where((w) => w.isNotEmpty && !_hesitations.contains(w.toLowerCase()))
      .toList();
  // Repeated-phrase stutter: if the same word starts a phrase again
  // later and what follows extends the earlier attempt, drop the
  // earlier attempt. Scan from the end so the final attempt wins.
  var changed = true;
  while (changed) {
    changed = false;
    final lower = words.map((w) => w.toLowerCase()).toList();
    outer:
    for (var i = 0; i < words.length; i++) {
      for (var j = i + 1; j < words.length; j++) {
        if (lower[j] != lower[i]) continue;
        // Length of common run starting at i and j.
        var k = 0;
        while (i + k < j &&
            j + k < words.length &&
            lower[i + k] == lower[j + k]) {
          k++;
        }
        // Earlier attempt is a prefix/fragment of the later one
        // (possibly with its last word still incomplete).
        final frag = i + k < j ? lower[i + k] : null;
        final next = j + k < words.length ? lower[j + k] : null;
        final incomplete = frag != null &&
            next != null &&
            frag.length >= 3 &&
            next.startsWith(frag);
        if (k >= 1 && (i + k == j || incomplete)) {
          words = [...words.sublist(0, i), ...words.sublist(j)];
          changed = true;
          break outer;
        }
      }
    }
  }
  // Consecutive duplicates.
  final out = <String>[];
  for (final w in words) {
    if (out.isEmpty || out.last.toLowerCase() != w.toLowerCase()) out.add(w);
  }
  return out.join(' ');
}

/// Merge successive recognizer transcripts. Partials are cumulative
/// REVISIONS of the same sentence, not segments (v1.0.12: joining
/// them produced "cate categ category trans category transport…"
/// stutter). Prefer the longer single result when one revises the
/// other; only overlap-join/append when they are genuinely disjoint
/// (first words dropped, then a restart).
String mergeTranscript(String prev, String next) {
  final a = cleanTranscript(prev);
  final b = cleanTranscript(next);
  if (a.isEmpty) return b;
  if (b.isEmpty) return a;
  final al = a.toLowerCase(), bl = b.toLowerCase();
  if (bl.contains(al)) return b;
  if (al.contains(bl)) return a;
  final aw = a.split(' '), bw = b.split(' ');
  final awl = aw.map((w) => w.toLowerCase()).toList();
  final bwl = bw.map((w) => w.toLowerCase()).toList();
  // Revision of the same sentence: shared prefix or suffix covering
  // most of the shorter one -> keep the longer single result.
  var prefix = 0;
  while (prefix < awl.length &&
      prefix < bwl.length &&
      awl[prefix] == bwl[prefix]) {
    prefix++;
  }
  var suffix = 0;
  while (suffix < awl.length - prefix &&
      suffix < bwl.length - prefix &&
      awl[awl.length - 1 - suffix] == bwl[bwl.length - 1 - suffix]) {
    suffix++;
  }
  final shorter = awl.length < bwl.length ? awl.length : bwl.length;
  if (prefix + suffix >= shorter - 1 && shorter >= 2) {
    return awl.length >= bwl.length ? a : b;
  }
  for (var k = aw.length < bw.length ? aw.length : bw.length; k > 0; k--) {
    if (awl.sublist(aw.length - k).join(' ') == bwl.sublist(0, k).join(' ')) {
      return cleanTranscript([...aw, ...bw.sublist(k)].join(' '));
    }
  }
  if (bwl.every(awl.contains)) return a;
  if (awl.every(bwl.contains)) return b;
  return cleanTranscript('$a $b');
}

const _incomeWords = {
  'income', 'received', 'receive', 'earned', 'earn', 'pelam', 'peyechi',
  'peye', 'joma', 'got', 'get', 'given', 'credited', 'deposit',
  'deposited', 'ashlo', 'esheche', 'dilo',
};
const _expenseWords = {
  'expense', 'spent', 'spend', 'khoroch', 'kharoch', 'khoroc', 'paid',
  'pay', 'dilam', 'kinlam', 'cost', 'costs', 'bought', 'buy', 'gave',
  'give', 'charged', 'kinechi', 'kinte', 'gelo',
};
const _currencyWords = {'taka', 'tk', 'bdt', 'dollar', 'dollars', 'yen', '৳'};
const _filler = {
  'uh', 'um', 'umm', 'uhh', 'erm', 'ah', 'hmm', 'mm',
  'please', 'add', 'entry', 'transaction', 'the', 'a', 'an', 'for', 'ami',
  'ajke', 'today', 'of', 'to', 'in', 'on', 'with', 'from', 'my', 'this',
  'is', 'was', 'holo', 'hoyeche', 'korechi', 'korlam', 'diye', 'niye',
  // Natural-speech filler (v1.0.9): pronouns, auxiliaries, vague nouns.
  'i', 'me', 'we', 'you', 'it', 'that', 'just', 'really', 'about',
  'around', 'like', 'journey', 'trip', 'money', 'taka', 'tk', 'e', 'te',
  'ta', 'er', 'ar', 'kore', 'kora', 'korte', 'hobe', 'hoye', 'giye',
  'eshe', 'ashar', 'jawar', 'going', 'went', 'came', 'come', 'had',
  'have', 'has', 'did', 'do', 'done', 'some', 'something', 'thing',
  'stuff', 'total', 'altogether', 'nearly', 'almost', 'only', 'per',
  'each', 'at', 'by', 'into', 'out', 'up', 'down', 'over', 'again',
  'yesterday', 'tomorrow', 'morning', 'evening', 'night', 'noon',
  'kalke', 'gotokal', 'shokale', 'rate', 'dupure', 'bikale',
};

/// Keyword -> candidate categories (in preference order) for natural
/// speech (v1.0.9). Only applied when that category exists in the
/// user's own list; explicit "category X" and exact category-name
/// matches always win. The keyword stays in the description.
/// Candidate category names for a free-text label (quick-chip
/// auto-match, v1.0.10): inference dictionary lookup per word.
List<String> inferCategoryCandidates(String label) {
  final out = <String>[];
  for (final w in label.toLowerCase().split(RegExp(r'[^a-z]+'))) {
    for (final c in _inference[w] ?? const <String>[]) {
      if (!out.contains(c)) out.add(c);
    }
  }
  return out;
}

const _inference = <String, List<String>>{
  // Transportation
  'rickshaw': ['Transportation'], 'rikshaw': ['Transportation'],
  'bus': ['Transportation'], 'cng': ['Transportation'],
  'uber': ['Transportation'], 'pathao': ['Transportation'],
  'taxi': ['Transportation'], 'train': ['Transportation'],
  'metro': ['Transportation'], 'fare': ['Transportation'],
  'vara': ['Transportation'], 'bhara': ['Transportation'],
  'petrol': ['Transportation'], 'fuel': ['Transportation'],
  'launch': ['Transportation', 'Travel'],
  // Food
  'lunch': ['Food'], 'dinner': ['Food'], 'breakfast': ['Food'],
  'tea': ['Food'], 'coffee': ['Food'], 'restaurant': ['Food'],
  'biryani': ['Food'], 'burger': ['Food'], 'pizza': ['Food'],
  'snack': ['Food'], 'snacks': ['Food'], 'cha': ['Food'],
  'nashta': ['Food'], 'nasta': ['Food'], 'khawa': ['Food'],
  'khabar': ['Food'], 'meal': ['Food'], 'hotel': ['Food'],
  // Groceries
  'bazaar': ['Groceries'], 'bazar': ['Groceries'],
  'groceries': ['Groceries'], 'grocery': ['Groceries'],
  'rice': ['Groceries'], 'vegetables': ['Groceries'],
  'shobji': ['Groceries'], 'chal': ['Groceries'],
  'fish': ['Groceries'], 'mach': ['Groceries'],
  'meat': ['Groceries'], 'mangsho': ['Groceries'],
  // Education / Tuition
  'tuition': ['Tuition', 'Education'],
  'coaching': ['Tuition', 'Education'],
  'course': ['Education'], 'book': ['Education'],
  'boi': ['Education'], 'exam': ['Education'],
  'university': ['Education'], 'school': ['Education'],
  'college': ['Education'], 'print': ['Education', 'Others'],
  'photocopy': ['Education'], 'stationery': ['Education'],
  // Bills
  'recharge': ['Bills'], 'internet': ['Bills'], 'wifi': ['Bills'],
  'mobile': ['Bills'], 'electricity': ['Bills'],
  'bidyut': ['Bills'], 'rent': ['Bills', 'Housing'],
  'basha': ['Bills', 'Housing'], 'gas': ['Bills'],
  'water': ['Bills'],
  // Health
  'medicine': ['Health'], 'oshudh': ['Health'], 'doctor': ['Health'],
  'hospital': ['Health'], 'pharmacy': ['Health'],
  // Entertainment
  'movie': ['Entertainment'], 'cinema': ['Entertainment'],
  'game': ['Entertainment'], 'ticket': ['Entertainment', 'Travel'],
  // Clothing / Shopping
  'shirt': ['Clothing', 'Shopping'], 'pants': ['Clothing', 'Shopping'],
  'shoes': ['Clothing', 'Shopping'], 'juta': ['Clothing', 'Shopping'],
  'dress': ['Clothing', 'Shopping'], 'panjabi': ['Clothing'],
  'phone': ['Shopping', 'Gadgets'], 'headphone': ['Shopping'],
  'earbuds': ['Shopping'],
  // Income-ish
  'salary': ['Salary'], 'beton': ['Salary'],
  'allowance': ['Allowance'], 'bonus': ['Bonus'],
  'refund': ['Refund'], 'cashback': ['Cashback'],
  'dividend': ['Dividend'], 'interest': ['Interest'],
  'gift': ['Gifts'], 'upohar': ['Gifts'],
};

/// Small numbers: English + common Bangla transliteration.
const _small = <String, double>{
  'zero': 0, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5,
  'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, 'eleven': 11,
  'twelve': 12, 'thirteen': 13, 'fourteen': 14, 'fifteen': 15,
  'sixteen': 16, 'seventeen': 17, 'eighteen': 18, 'nineteen': 19,
  'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50, 'sixty': 60,
  'seventy': 70, 'eighty': 80, 'ninety': 90,
  // Bangla (transliterated as commonly typed/spoken to an en recognizer)
  'ek': 1, 'dui': 2, 'du': 2, 'tin': 3, 'char': 4, 'pach': 5, 'panch': 5,
  'choy': 6, 'sat': 7, 'aat': 8, 'noy': 9, 'dosh': 10, 'dos': 10,
  'egaro': 11, 'baro': 12, 'tero': 13, 'chouddo': 14, 'ponero': 15,
  'sholo': 16, 'sotero': 17, 'atharo': 18, 'unish': 19, 'bish': 20,
  'kuri': 20, 'trish': 30, 'challish': 40, 'ponchash': 50, 'panchash': 50,
  'shat': 60, 'sottor': 70, 'ashi': 80, 'nobboi': 90, 'eksho': 100,
  // Bangla script number words
  'এক': 1, 'দুই': 2, 'তিন': 3, 'চার': 4, 'পাঁচ': 5, 'ছয়': 6, 'সাত': 7,
  'আট': 8, 'নয়': 9, 'দশ': 10, 'এগারো': 11, 'বারো': 12, 'তেরো': 13,
  'চৌদ্দ': 14, 'পনেরো': 15, 'ষোলো': 16, 'সতেরো': 17, 'আঠারো': 18,
  'উনিশ': 19, 'বিশ': 20, 'কুড়ি': 20, 'পঁচিশ': 25, 'ত্রিশ': 30,
  'পঁয়ত্রিশ': 35, 'চল্লিশ': 40, 'পঁয়তাল্লিশ': 45, 'পঞ্চাশ': 50,
  'পঞ্চান্ন': 55, 'ষাট': 60, 'পঁয়ষট্টি': 65, 'সত্তর': 70,
  'পঁচাত্তর': 75, 'আশি': 80, 'পঁচাশি': 85, 'নব্বই': 90,
  'পঁচানব্বই': 95, 'নিরানব্বই': 99, 'একশো': 100, 'একশ': 100,
  // Glued hundreds, as recognizers emit them: পাঁচশো = পাঁচ+শো = 500
  'দুইশো': 200, 'দুইশ': 200, 'তিনশো': 300, 'তিনশ': 300,
  'চারশো': 400, 'চারশ': 400, 'পাঁচশো': 500, 'পাঁচশ': 500,
  'ছয়শো': 600, 'ছয়শ': 600, 'সাতশো': 700, 'সাতশ': 700,
  'আটশো': 800, 'আটশ': 800, 'নয়শো': 900, 'নয়শ': 900,
  'এগারোশো': 1100, 'বারোশো': 1200, 'তেরোশো': 1300,
  'চৌদ্দশো': 1400, 'পনেরোশো': 1500, 'ষোলোশো': 1600,
  'সতেরোশো': 1700, 'আঠারোশো': 1800, 'উনিশশো': 1900, 'বিশশো': 2000,
  'duisho': 200, 'tinsho': 300, 'charsho': 400, 'pachsho': 500,
  'choyso': 600, 'choysoh': 600, 'satsho': 700, 'aatsho': 800,
  'noyso': 900, 'barosho': 1200,
};
const _scales = <String, double>{
  'hundred': 100, 'sho': 100, 'shoto': 100,
  'thousand': 1000, 'hajar': 1000, 'hazar': 1000,
  'lakh': 100000, 'lac': 100000, 'million': 1000000, 'crore': 10000000,
  'শো': 100, 'শত': 100, 'হাজার': 1000, 'লাখ': 100000, 'কোটি': 10000000,
};

const _bnDigits = {
  '০': '0', '১': '1', '২': '2', '৩': '3', '৪': '4',
  '৫': '5', '৬': '6', '৭': '7', '৮': '8', '৯': '9',
};

/// Bangla-script words translated to their English/parser equivalents
/// (v1.0.9), so description comes out in English ("চা" -> "Tea") and
/// inference/verbs/numbers reuse the English machinery.
const _bnWords = <String, String>{
  'চা': 'tea', 'কফি': 'coffee', 'ভাত': 'meal', 'রিকশা': 'rickshaw',
  'বাস': 'bus', 'বাজার': 'bazaar', 'ওষুধ': 'medicine', 'বই': 'book',
  'টিউশন': 'tuition', 'বেতন': 'salary', 'ভাড়া': 'fare',
  'মোবাইল': 'mobile', 'রিচার্জ': 'recharge', 'সিনেমা': 'movie',
  'জামা': 'dress', 'শার্ট': 'shirt', 'লাঞ্চ': 'lunch', 'ডিনার': 'dinner',
  'নাস্তা': 'nashta', 'বিরিয়ানি': 'biryani', 'ডাক্তার': 'doctor',
  'হাসপাতাল': 'hospital', 'ইন্টারনেট': 'internet', 'বিদ্যুৎ': 'electricity',
  'পানি': 'water', 'গ্যাস': 'gas', 'মাছ': 'fish', 'মাংস': 'meat',
  'সবজি': 'vegetables', 'চাল': 'chal', 'জুতা': 'shoes', 'উপহার': 'gift',
  'বোনাস': 'bonus', 'ভাতা': 'allowance', 'ফি': 'fee', 'পরীক্ষা': 'exam',
  'বিশ্ববিদ্যালয়': 'university', 'স্কুল': 'school', 'কলেজ': 'college',
  'কোচিং': 'coaching', 'সিএনজি': 'cng', 'উবার': 'uber', 'পাঠাও': 'pathao',
  'ট্রেন': 'train', 'টিকিট': 'ticket', 'খাবার': 'khabar', 'হোটেল': 'hotel',
  'ফার্মেসি': 'pharmacy', 'বিল': 'bill', 'বাসা': 'basha', 'ফোন': 'phone',
  'টাকা': 'taka', 'ক্যাটাগরি': 'category', 'অ্যাকাউন্ট': 'account',
  // verbs
  'খাইছি': 'expense', 'খেয়েছি': 'expense', 'খেলাম': 'expense',
  'খরচ': 'khoroch', 'দিলাম': 'dilam', 'দিয়েছি': 'dilam',
  'কিনলাম': 'kinlam', 'কিনেছি': 'kinlam', 'পাইছি': 'pelam',
  'পেয়েছি': 'pelam', 'পেলাম': 'pelam', 'আয়': 'income',
  'উপার্জন': 'income', 'জমা': 'joma', 'গেলো': 'gelo',
  // filler
  'আমি': 'i', 'আজকে': 'today', 'কালকে': 'yesterday', 'হলো': 'holo',
  'হয়েছে': 'holo', 'করেছি': 'korechi', 'করলাম': 'korlam',
  'দিয়ে': 'diye', 'নিয়ে': 'niye', 'জন্য': 'for', 'টা': 'ta',
  'এর': 'er', 'আর': 'ar', 'ছিল': 'was', 'সকালে': 'morning',
  'রাতে': 'night', 'দুপুরে': 'noon', 'বিকালে': 'evening',
};

List<String> _tokens(String raw) {
  var s = raw.toLowerCase();
  _bnDigits.forEach((k, v) => s = s.replaceAll(k, v));
  s = s.replaceAll('৳', ' taka ');
  // Split glued currency: 50tk / tk50 / 50taka
  s = s.replaceAllMapped(
      RegExp(r'(\d)(tk|taka)\b'), (m) => '${m[1]} ${m[2]}');
  s = s.replaceAllMapped(
      RegExp(r'\b(tk|taka)(\d)'), (m) => '${m[1]} ${m[2]}');
  s = s.replaceAll(RegExp(r"[-_/']"), ' ');
  // Unicode-aware: keep Bangla letters/marks, drop punctuation.
  s = s.replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}\s.,]', unicode: true), ' ');
  return s
      .split(RegExp(r'\s+'))
      .map((t) => t.replaceAll(RegExp(r'^[.,]+|[.,]+$'), ''))
      .where((t) => t.isNotEmpty)
      .map((t) => _bnWords[t] ?? t)
      .toList();
}

double? _digitValue(String t) {
  final clean = t.replaceAll(',', '');
  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(clean)) return null;
  return double.tryParse(clean);
}

bool _isNumberWord(String t) =>
    _small.containsKey(t) || _scales.containsKey(t) || t == 'point' ||
    t == 'and' || t == 'half';

/// Evaluate a run of number words/digits: "one hundred twenty" -> 120,
/// "dui sho pachash" style mixes, "1.5 thousand" -> 1500,
/// "fifty point five" -> 50.5, "half lakh" -> 50000.
double? _evalNumberRun(List<String> run) {
  if (run.isEmpty) return null;
  // Decimal point spoken: split at 'point'.
  final p = run.indexOf('point');
  if (p > 0 && p < run.length - 1) {
    final whole = _evalNumberRun(run.sublist(0, p));
    final fracWords = run.sublist(p + 1).where((t) => t != 'and').toList();
    if (whole != null && fracWords.isNotEmpty) {
      final digits = StringBuffer();
      for (final t in fracWords) {
        final d = _digitValue(t);
        if (d != null) {
          digits.write(d.toInt());
        } else if (_small[t] != null && _small[t]! < 10) {
          digits.write(_small[t]!.toInt());
        } else {
          return whole;
        }
      }
      return whole + double.parse('0.$digits');
    }
  }
  double total = 0, current = 0;
  var saw = false;
  for (final t in run) {
    if (t == 'and') continue;
    if (t == 'half') {
      current += 0.5;
      saw = true;
      continue;
    }
    final d = _digitValue(t);
    if (d != null) {
      current += d;
      saw = true;
      continue;
    }
    final small = _small[t];
    if (small != null) {
      current += small;
      saw = true;
      continue;
    }
    final scale = _scales[t];
    if (scale != null) {
      if (scale == 100) {
        current = (current == 0 ? 1 : current) * 100;
      } else {
        total += (current == 0 ? 1 : current) * scale;
        current = 0;
      }
      saw = true;
      continue;
    }
    return null;
  }
  return saw ? total + current : null;
}

int _levenshtein(String a, String b) {
  if (a == b) return 0;
  var prev = List.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = [i];
    for (var j = 1; j <= b.length; j++) {
      cur.add([
        prev[j] + 1,
        cur[j - 1] + 1,
        prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1),
      ].reduce((x, y) => x < y ? x : y));
    }
    prev = cur;
  }
  return prev[b.length];
}

/// Fuzzy single-token match: exact, prefix (transport -> transportation),
/// or small edit distance for longer words.
bool _fuzzyToken(String token, String nameWord) {
  if (token == nameWord) return true;
  if (token.length >= 4 && nameWord.startsWith(token)) return true;
  if (nameWord.length >= 4 && token.startsWith(nameWord)) return true;
  if (token.length >= 5 && _levenshtein(token, nameWord) <= 2) return true;
  return false;
}

/// Find [names] (possibly multi-word) in [tokens] starting at or after
/// [from]; returns (name, start, length) of the longest match.
(String, int, int)? _findName(
    List<String> tokens, List<String> names, {int from = 0}) {
  (String, int, int)? best;
  for (final name in names) {
    final parts = _tokens(name);
    if (parts.isEmpty) continue;
    for (var i = from; i + parts.length <= tokens.length; i++) {
      var ok = true;
      for (var j = 0; j < parts.length; j++) {
        if (!_fuzzyToken(tokens[i + j], parts[j])) {
          ok = false;
          break;
        }
      }
      if (ok && (best == null || parts.length > best.$3)) {
        best = (name, i, parts.length);
      }
    }
  }
  return best;
}

VoiceParse parseVoice(
  String raw, {
  List<VoiceCategory> categories = const [],
  List<String> accounts = const [],
}) {
  final tokens = _tokens(raw);
  final used = List.filled(tokens.length, false);

  // ---- type -----------------------------------------------------------
  var type = 'expense';
  var sawIncome = false, sawExpense = false;
  for (var i = 0; i < tokens.length; i++) {
    if (_incomeWords.contains(tokens[i])) {
      sawIncome = true;
      used[i] = true;
    } else if (_expenseWords.contains(tokens[i])) {
      sawExpense = true;
      used[i] = true;
    }
  }
  if (sawIncome && !sawExpense) type = 'income';

  // ---- explicit category: "category food" -----------------------------
  // Every marker is consumed, including partial recognizer fragments
  // ("cate", "categ", "category trans", "category transport" — v1.0.12
  // stutter); the LAST complete match wins.
  String? categoryName;
  bool isCatMarker(String t) =>
      t == 'category' ||
      t == 'catagory' ||
      t == 'ketegori' ||
      (t.length >= 4 && 'category'.startsWith(t));
  for (var catIdx = 0; catIdx < tokens.length; catIdx++) {
    if (!isCatMarker(tokens[catIdx])) continue;
    used[catIdx] = true;
    final m = _findName(
        tokens, categories.map((c) => c.name).toList(), from: catIdx + 1);
    // Only accept a match that starts right after "category" (allowing
    // one filler word), so a later description word is not stolen.
    if (m != null && m.$2 <= catIdx + 2) {
      // A fragment match ("trans" -> Transportation) only counts if
      // no complete match follows; still consume it either way.
      final exact = tokens[m.$2] ==
          _tokens(m.$1).first;
      if (exact || categoryName == null) categoryName = m.$1;
      for (var j = m.$2; j < m.$2 + m.$3; j++) {
        used[j] = true;
      }
    } else if (catIdx + 1 < tokens.length &&
        !_isNumberWord(tokens[catIdx + 1]) &&
        _digitValue(tokens[catIdx + 1]) == null) {
      used[catIdx + 1] = true; // unknown category word: drop it
    }
  }

  // ---- account: "account bkash" or a bare account name ----------------
  String? accountName;
  final accIdx = tokens.indexOf('account');
  if (accIdx >= 0) {
    used[accIdx] = true;
    final m = _findName(tokens, accounts, from: accIdx + 1);
    if (m != null && m.$2 <= accIdx + 2) {
      accountName = m.$1;
      for (var j = m.$2; j < m.$2 + m.$3; j++) {
        used[j] = true;
      }
    }
  }
  if (accountName == null && accounts.isNotEmpty) {
    final m = _findName(
        [for (var i = 0; i < tokens.length; i++) used[i] ? '' : tokens[i]],
        accounts);
    if (m != null) {
      accountName = m.$1;
      for (var j = m.$2; j < m.$2 + m.$3; j++) {
        used[j] = true;
      }
    }
  }

  // ---- amount ----------------------------------------------------------
  // Collect number runs; prefer one touching a currency word, else the
  // last run ("2 plates lunch 300" -> 300).
  final runs = <(int, int, double, bool)>[]; // start, end, value, currency
  var i = 0;
  while (i < tokens.length) {
    if (!used[i] &&
        (_digitValue(tokens[i]) != null || _isNumberWord(tokens[i])) &&
        tokens[i] != 'and') {
      var j = i;
      while (j < tokens.length &&
          !used[j] &&
          (_digitValue(tokens[j]) != null || _isNumberWord(tokens[j]))) {
        j++;
      }
      // Trim trailing 'and'.
      var end = j;
      while (end > i && tokens[end - 1] == 'and') {
        end--;
      }
      final v = _evalNumberRun(tokens.sublist(i, end));
      if (v != null && v > 0) {
        final currency = (i > 0 && _currencyWords.contains(tokens[i - 1])) ||
            (j < tokens.length && _currencyWords.contains(tokens[j]));
        runs.add((i, end, v, currency));
      }
      i = j;
    } else {
      i++;
    }
  }
  double? amount;
  if (runs.isNotEmpty) {
    final chosen = runs.lastWhere((r) => r.$4, orElse: () => runs.last);
    amount = chosen.$3;
    for (var j = chosen.$1; j < chosen.$2; j++) {
      used[j] = true;
    }
  }
  for (var j = 0; j < tokens.length; j++) {
    if (_currencyWords.contains(tokens[j])) used[j] = true;
  }

  // ---- category from remaining words ----------------------------------
  if (categoryName == null && categories.isNotEmpty) {
    final remaining = [
      for (var j = 0; j < tokens.length; j++) used[j] ? '' : tokens[j]
    ];
    // Prefer categories of the spoken type; fall back to any, and if the
    // matched category is income-only with no explicit type word, flip.
    var m = _findName(
        remaining,
        categories.where((c) => c.type == type).map((c) => c.name).toList());
    m ??= _findName(remaining, categories.map((c) => c.name).toList());
    if (m != null) {
      categoryName = m.$1;
      for (var j = m.$2; j < m.$2 + m.$3; j++) {
        used[j] = true;
      }
      if (!sawIncome && !sawExpense) {
        final match = categories.where((c) => c.name == categoryName);
        if (match.isNotEmpty) type = match.first.type;
      }
    }
  } else if (categoryName != null && !sawIncome && !sawExpense) {
    final match = categories.where((c) => c.name == categoryName);
    if (match.isNotEmpty) type = match.first.type;
  }

  // ---- category inference from keywords (natural speech) --------------
  if (categoryName == null && categories.isNotEmpty) {
    for (var j = 0; j < tokens.length && categoryName == null; j++) {
      if (used[j]) continue;
      var candidates = _inference[tokens[j]];
      if (candidates == null && tokens[j].length >= 5) {
        // Misheard keyword ("riekshavara" -> rickshaw).
        for (final key in _inference.keys) {
          if (key.length < 4 || key[0] != tokens[j][0]) continue;
          final head = tokens[j].length > key.length + 1
              ? tokens[j].substring(0, key.length + 1)
              : tokens[j];
          if (_levenshtein(head, key) <= 2) {
            candidates = _inference[key];
            break;
          }
        }
      }
      if (candidates == null) continue;
      for (final cand in candidates) {
        final match = categories.where(
            (c) => c.name.toLowerCase() == cand.toLowerCase());
        if (match.isEmpty) continue;
        // Respect an explicitly spoken type: an expense-only category
        // is not forced onto an income sentence (and vice versa).
        if ((sawIncome || sawExpense) && match.first.type != type) continue;
        categoryName = match.first.name;
        if (!sawIncome && !sawExpense) type = match.first.type;
        break;
      }
    }
  }

  // ---- description: whatever is left ----------------------------------
  // Fuzzy-canonicalize misheard known title words (v1.0.12:
  // "riekshavara" -> "rickshaw": near-match on the keyword-length
  // prefix, trailing fare suffix ignored) and drop stutter repeats.
  String canonical(String t) {
    if (_inference.containsKey(t) || t.length < 5) return t;
    String? best;
    var bestDist = 3;
    for (final key in _inference.keys) {
      if (key.length < 4) continue;
      final head =
          t.length > key.length + 1 ? t.substring(0, key.length + 1) : t;
      final d = _levenshtein(head, key);
      if (d < bestDist || (d == bestDist && best != null && key.length > best.length)) {
        // Require a shared start so unrelated words are untouched.
        if (head[0] == key[0] && d <= 2) {
          best = key;
          bestDist = d;
        }
      }
    }
    if (best == 'rikshaw') return 'rickshaw';
    if (best == 'bazar') return 'bazaar';
    return best ?? t;
  }

  final descTokens = <String>[];
  for (var j = 0; j < tokens.length; j++) {
    if (used[j] || _filler.contains(tokens[j])) continue;
    // Partial category-name fragments left over from stutter
    // ("trans", "transport" when Transportation already chosen).
    if (categoryName != null &&
        tokens[j].length >= 4 &&
        _tokens(categoryName).any((p) => p.startsWith(tokens[j]))) {
      continue;
    }
    final c = canonical(tokens[j]);
    if (descTokens.isEmpty || descTokens.last != c) descTokens.add(c);
  }
  var description = descTokens.join(' ');
  if (description.isEmpty) description = categoryName ?? '';
  if (description.isNotEmpty) {
    description = description
        .split(' ')
        .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  return VoiceParse(
    raw: raw,
    amount: amount,
    type: type,
    categoryName: categoryName,
    accountName: accountName,
    description: description,
  );
}


/// Relative date/time from spoken Bangla/English (v1.0.18).
/// "ajke shokale 10 tay" -> today 10:00, "gotokal rate" -> yesterday 21:00.
DateTime? parseRelativeDateTime(String text, {DateTime? now}) {
  final t = ' ${text.toLowerCase()} ';
  final n = now ?? DateTime.now();
  int? dayOffset;
  if (RegExp(r'\b(ajke|aajke|aj|today)\b').hasMatch(t)) dayOffset = 0;
  if (RegExp(r'\b(gotokal|goto kal|gotokale|yesterday)\b').hasMatch(t)) dayOffset = -1;
  if (RegExp(r'\b(agamikal|agami kal|tomorrow)\b').hasMatch(t)) dayOffset = 1;
  int? hour, minute = 0;
  final m = RegExp(r'(\d{1,2})(?::(\d{2}))?\s*(am|pm|tay|ta|টায়|টা)?\b').allMatches(t);
  for (final x in m) {
    final h = int.parse(x.group(1)!);
    final suf = x.group(3);
    if (suf != null || x.group(2) != null) {
      if (h >= 1 && h <= 12) { hour = h; minute = int.tryParse(x.group(2) ?? '0') ?? 0;
        if (suf == 'pm' && hour < 12) hour += 12;
        if (suf == 'am' && hour == 12) hour = 0;
      }
      break;
    }
  }
  final morning = RegExp(r'\b(shokale|shokal|sokale|morning)\b').hasMatch(t);
  final noon = RegExp(r'\b(dupure|dupur|noon|afternoon)\b').hasMatch(t);
  final evening = RegExp(r'\b(bikale|bikal|shondhay|evening)\b').hasMatch(t);
  final night = RegExp(r'\b(rate|raate|ratre|night)\b').hasMatch(t);
  if (hour != null) {
    if ((evening || night || noon) && hour < 12) hour += 12;
    if (morning && hour == 12) hour = 0;
  } else if (morning) { hour = 9; }
  else if (noon) { hour = 13; }
  else if (evening) { hour = 17; }
  else if (night) { hour = 21; }
  if (dayOffset == null && hour == null) return null;
  final d = DateTime(n.year, n.month, n.day + (dayOffset ?? 0),
      hour ?? n.hour, hour == null ? n.minute : minute!);
  return d;
}
