import '../ast/nodes.dart';
import '../parser/result.dart';
import 'speech_names.dart';

/// A language for spoken math.
enum SpeechLanguage {
  /// English (ClearSpeak-like phrasing).
  english,

  /// Arabic (Modern Standard Arabic school phrasing).
  arabic,

  /// Spanish. DRAFT: not yet checked by a native reader.
  spanish,

  /// French. DRAFT: not yet checked by a native reader.
  french,

  /// German. DRAFT: not yet checked by a native reader.
  german,

  /// Portuguese. DRAFT: not yet checked by a native reader.
  portuguese,

  /// Bengali, words after what they govern (postpositions). DRAFT: not
  /// yet checked by a native reader.
  bengali,

  /// Hindi, words after what they govern (postpositions). DRAFT: not yet
  /// checked by a native reader.
  hindi,
}

/// How much structure speech announces.
enum SpeechVerbosity {
  /// Shortest: structures read inline ("a plus b over c"), no ends
  /// announced. For listeners who know the formula's shape.
  brief,

  /// Short structures read naturally, larger ones announce their parts
  /// and end (the default).
  normal,

  /// Every fraction, root and group announces its parts and end, for
  /// listeners following unfamiliar or deeply nested formulas.
  verbose,
}

/// Speaks a formula as text for screen readers and text-to-speech.
///
/// Short structures read naturally ("x squared", "a over b"); larger ones
/// announce their parts ("the fraction with numerator … and denominator
/// …, end fraction") so the listener can follow nesting.
String toSpeech(
  ParseResult result, {
  SpeechLanguage language = SpeechLanguage.english,
  SpeechVerbosity verbosity = SpeechVerbosity.normal,
}) {
  final s = _Speaker(switch (language) {
    SpeechLanguage.english => _english,
    SpeechLanguage.arabic => _arabic,
    SpeechLanguage.spanish => _spanish,
    SpeechLanguage.french => _french,
    SpeechLanguage.german => _german,
    SpeechLanguage.portuguese => _portuguese,
    SpeechLanguage.bengali => _bengali,
    SpeechLanguage.hindi => _hindi,
  }, verbosity);
  s.nodes(result.root.nodes);
  return s.result();
}

/// Words for one language.
final class _Words {
  const _Words(
    this.symbols,
    this.phrases, {
    this.postpositional = false,
    this.binomReversed = false,
  });
  final Map<String, String> symbols;
  final Map<String, String> phrases;

  /// "from", "to" and the roots follow what they govern ("i = 1 থেকে").
  final bool postpositional;

  /// A binomial is read lower part first ("k parmi n").
  final bool binomReversed;
}

const _english = _Words(
  {
    '+': 'plus', '−': 'minus', '±': 'plus or minus', '∓': 'minus or plus', //
    '×': 'times', '⋅': 'times', '÷': 'divided by', '∗': 'times', '/': 'over',
    '=': 'equals', '≠': 'is not equal to', '<': 'is less than',
    '>': 'is greater than', '≤': 'is less than or equal to',
    '≥': 'is greater than or equal to', '≈': 'is approximately equal to',
    '≡': 'is equivalent to', '∼': 'is similar to', '≅': 'is congruent to',
    '∝': 'is proportional to', '∈': 'is an element of',
    '∉': 'is not an element of', '⊂': 'is a subset of',
    '⊆': 'is a subset of or equal to', '⊃': 'is a superset of',
    '∪': 'union', '∩': 'intersection', '∖': 'set minus', '→': 'goes to',
    '←': 'left arrow', '⇒': 'implies', '⟹': 'implies', '⇔': 'if and only if',
    '⟺': 'if and only if', '↦': 'maps to', '∞': 'infinity',
    '∂': 'partial', '∇': 'nabla', '∀': 'for all', '∃': 'there exists',
    '∅': 'the empty set',
    '¬': 'not',
    '∧': 'and',
    '∨': 'or',
    '∘': 'composed with',
    '…': 'dot dot dot', '⋯': 'dot dot dot', '′': 'prime', '°': 'degrees',
    '!': 'factorial', ',': 'comma', ';': 'semicolon', ':': 'colon',
    '∣': 'divides', '∥': 'is parallel to', '⊥': 'is perpendicular to',
    'ℝ': 'the real numbers', 'ℕ': 'the natural numbers',
    'ℤ': 'the integers', 'ℚ': 'the rational numbers',
    'ℂ': 'the complex numbers',
    'α': 'alpha', 'β': 'beta', 'γ': 'gamma', 'δ': 'delta', 'ϵ': 'epsilon',
    'ε': 'epsilon', 'ζ': 'zeta', 'η': 'eta', 'θ': 'theta', 'ϑ': 'theta',
    'ι': 'iota', 'κ': 'kappa', 'λ': 'lambda', 'μ': 'mu', 'ν': 'nu', 'ξ': 'xi',
    'π': 'pi', 'ρ': 'rho', 'σ': 'sigma', 'τ': 'tau', 'υ': 'upsilon',
    'ϕ': 'phi', 'φ': 'phi', 'χ': 'chi', 'ψ': 'psi', 'ω': 'omega',
    'Γ': 'capital gamma', 'Δ': 'capital delta', 'Θ': 'capital theta',
    'Λ': 'capital lambda', 'Ξ': 'capital xi', 'Π': 'capital pi',
    'Σ': 'capital sigma', 'Φ': 'capital phi', 'Ψ': 'capital psi',
    'Ω': 'capital omega',
  },
  {
    'squared': 'squared',
    'cubed': 'cubed',
    'power': 'to the power of',
    'endPower': 'end exponent',
    'sub': 'sub',
    'over': 'over',
    'fraction': 'the fraction with numerator',
    'denominator': 'and denominator',
    'endFraction': 'end fraction',
    'sqrt': 'the square root of',
    'cbrt': 'the cube root of',
    'root': 'the root of index',
    'of': 'of',
    'endRoot': 'end root',
    'sum': 'the sum',
    'product': 'the product',
    'integral': 'the integral',
    'from': 'from',
    'to': 'to',
    'limit': 'the limit as',
    'open': 'open paren',
    'close': 'close paren',
    'binom': 'choose',
    'matrix': 'matrix',
    'row': 'row',
    'column': 'column',
    'endMatrix': 'end matrix',
    'cases': 'cases',
    'otherwise': 'otherwise',
    'hat': 'hat',
    'bar': 'bar',
    'vec': 'vector',
    'dot': 'dot',
    'tilde': 'tilde',
    'table': 'table',
    'endTable': 'end table',
    'list': 'list',
    'item': 'item',
    'endList': 'end list',
    'by': 'by',
  },
);

const _arabic = _Words(
  {
    // Reviewed with the original Arabic support.
    '+': 'زائد', '−': 'ناقص', '±': 'زائد أو ناقص', '×': 'ضرب', '⋅': 'ضرب', //
    '÷': 'قسمة', '/': 'على', '=': 'يساوي', '≠': 'لا يساوي', '<': 'أصغر من',
    '>': 'أكبر من', '≤': 'أصغر من أو يساوي', '≥': 'أكبر من أو يساوي',
    '≈': 'يساوي تقريبًا', '∈': 'ينتمي إلى', '∉': 'لا ينتمي إلى',
    '⊂': 'مجموعة جزئية من', '∪': 'اتحاد', '∩': 'تقاطع', '→': 'يؤول إلى',
    '⇒': 'يؤدي إلى', '⇔': 'إذا وفقط إذا', '∞': 'ما لا نهاية', '∀': 'لكل',
    '∃': 'يوجد', '∅': 'المجموعة الخالية', '′': 'مشتقة', '°': 'درجة',
    '!': 'مضروب', 'π': 'باي', 'α': 'ألفا', 'β': 'بيتا', 'θ': 'ثيتا',
    'λ': 'لامدا', 'μ': 'ميو', 'σ': 'سيجما', 'Δ': 'دلتا',
    // DRAFT (2026-10-01): written to match the English table, not yet
    // checked by a native reader of Arabic mathematics.
    '∓': 'ناقص أو زائد', '∗': 'ضرب', '≡': 'يطابق', '∼': 'يشابه',
    '≅': 'يطابق', '∝': 'يتناسب مع', '⊆': 'مجموعة جزئية من أو تساوي',
    '⊃': 'يحتوي', '⊇': 'يحتوي أو يساوي', '∖': 'فرق', '←': 'سهم إلى اليسار',
    '⟹': 'يؤدي إلى', '⟺': 'إذا وفقط إذا', '↦': 'يرسل إلى',
    '↑': 'سهم إلى الأعلى', '↓': 'سهم إلى الأسفل', '↔': 'سهم في الاتجاهين',
    '∂': 'تفاضل جزئي', '∇': 'نابلا', '¬': 'نفي', '∧': 'و', '∨': 'أو',
    '∘': 'تركيب', '…': 'وهكذا', '⋯': 'وهكذا', ',': 'فاصلة',
    ';': 'فاصلة منقوطة', ':': 'نقطتان', '∣': 'يقسم', '∥': 'يوازي',
    '⊥': 'عمودي على', 'ℝ': 'الأعداد الحقيقية', 'ℕ': 'الأعداد الطبيعية',
    'ℤ': 'الأعداد الصحيحة', 'ℚ': 'الأعداد النسبية',
    'ℂ': 'الأعداد المركبة', 'γ': 'غاما', 'δ': 'دلتا', 'ϵ': 'إبسيلون',
    'ε': 'إبسيلون', 'ζ': 'زيتا', 'η': 'إيتا', 'ϑ': 'ثيتا', 'ι': 'يوتا',
    'κ': 'كابا', 'ν': 'نيو', 'ξ': 'كساي', 'ρ': 'رو', 'τ': 'تاو',
    'υ': 'أبسيلون', 'ϕ': 'فاي', 'φ': 'فاي', 'χ': 'كاي', 'ψ': 'بساي',
    'ω': 'أوميغا', 'Γ': 'غاما الكبيرة', 'Θ': 'ثيتا الكبيرة',
    'Λ': 'لامدا الكبيرة', 'Ξ': 'كساي الكبيرة', 'Π': 'باي الكبيرة',
    'Σ': 'سيجما الكبيرة', 'Φ': 'فاي الكبيرة', 'Ψ': 'بساي الكبيرة',
    'Ω': 'أوميغا الكبيرة',
  },
  {
    'squared': 'تربيع',
    'cubed': 'تكعيب',
    'power': 'أس',
    'endPower': 'نهاية الأس',
    'sub': 'دليل',
    'over': 'على',
    'fraction': 'الكسر بسطه',
    'denominator': 'ومقامه',
    'endFraction': 'نهاية الكسر',
    'sqrt': 'الجذر التربيعي لـ',
    'cbrt': 'الجذر التكعيبي لـ',
    'root': 'الجذر من الرتبة',
    'of': 'لـ',
    'endRoot': 'نهاية الجذر',
    'sum': 'مجموع',
    'product': 'جداء',
    'integral': 'تكامل',
    'from': 'من',
    'to': 'إلى',
    'limit': 'نهاية عندما',
    'open': 'قوس',
    'close': 'إغلاق القوس',
    'binom': 'توافيق',
    'matrix': 'مصفوفة',
    'row': 'صف',
    'column': 'عمود',
    'endMatrix': 'نهاية المصفوفة',
    'cases': 'حالات',
    'otherwise': 'غير ذلك',
    'hat': 'قبعة',
    'bar': 'خط علوي',
    'vec': 'متجه',
    'dot': 'نقطة',
    'tilde': 'تلدة',
    // DRAFT (2026-10-02): not yet checked by a native reader.
    'table': 'جدول',
    'endTable': 'نهاية الجدول',
    'list': 'قائمة',
    'item': 'عنصر',
    'endList': 'نهاية القائمة',
    'by': 'في',
  },
);

// DRAFT (2026-10-03): written to match the English table, not yet
// checked by a native reader of Spanish mathematics.
const _spanish = _Words(
  {
    '+': 'más',
    '−': 'menos',
    '±': 'más o menos',
    '∓': 'menos o más',
    '×': 'por',
    '⋅': 'por',
    '÷': 'entre',
    '∗': 'por',
    '/': 'sobre',
    '=': 'igual a',
    '≠': 'distinto de',
    '<': 'menor que',
    '>': 'mayor que',
    '≤': 'menor o igual que',
    '≥': 'mayor o igual que',
    '≈': 'aproximadamente igual a',
    '≡': 'equivalente a',
    '∼': 'semejante a',
    '≅': 'congruente con',
    '∝': 'proporcional a',
    '∈': 'pertenece a',
    '∉': 'no pertenece a',
    '⊂': 'subconjunto de',
    '⊆': 'subconjunto o igual a',
    '⊃': 'superconjunto de',
    '∪': 'unión',
    '∩': 'intersección',
    '∖': 'menos',
    '→': 'tiende a',
    '←': 'flecha a la izquierda',
    '⇒': 'implica',
    '⟹': 'implica',
    '⇔': 'si y solo si',
    '⟺': 'si y solo si',
    '↦': 'se asigna a',
    '∞': 'infinito',
    '∂': 'parcial',
    '∇': 'nabla',
    '∀': 'para todo',
    '∃': 'existe',
    '∅': 'el conjunto vacío',
    '¬': 'no',
    '∧': 'y',
    '∨': 'o',
    '∘': 'compuesta con',
    '…': 'puntos suspensivos',
    '⋯': 'puntos suspensivos',
    '′': 'prima',
    '°': 'grados',
    '!': 'factorial',
    ',': 'coma',
    ';': 'punto y coma',
    ':': 'dos puntos',
    '∣': 'divide a',
    '∥': 'paralela a',
    '⊥': 'perpendicular a',
    'ℝ': 'los números reales',
    'ℕ': 'los números naturales',
    'ℤ': 'los números enteros',
    'ℚ': 'los números racionales',
    'ℂ': 'los números complejos',
    'α': 'alfa',
    'β': 'beta',
    'γ': 'gamma',
    'δ': 'delta',
    'ϵ': 'épsilon',
    'ε': 'épsilon',
    'ζ': 'zeta',
    'η': 'eta',
    'θ': 'theta',
    'ϑ': 'theta',
    'ι': 'iota',
    'κ': 'kappa',
    'λ': 'lambda',
    'μ': 'mu',
    'ν': 'nu',
    'ξ': 'xi',
    'π': 'pi',
    'ρ': 'ro',
    'σ': 'sigma',
    'τ': 'tau',
    'υ': 'ípsilon',
    'ϕ': 'fi',
    'φ': 'fi',
    'χ': 'ji',
    'ψ': 'psi',
    'ω': 'omega',
    'Γ': 'gamma mayúscula',
    'Δ': 'delta mayúscula',
    'Θ': 'theta mayúscula',
    'Λ': 'lambda mayúscula',
    'Ξ': 'xi mayúscula',
    'Π': 'pi mayúscula',
    'Σ': 'sigma mayúscula',
    'Φ': 'fi mayúscula',
    'Ψ': 'psi mayúscula',
    'Ω': 'omega mayúscula',
  },
  {
    'squared': 'al cuadrado',
    'cubed': 'al cubo',
    'power': 'elevado a',
    'endPower': 'fin del exponente',
    'sub': 'subíndice',
    'over': 'sobre',
    'fraction': 'la fracción con numerador',
    'denominator': 'y denominador',
    'endFraction': 'fin de la fracción',
    'sqrt': 'la raíz cuadrada de',
    'cbrt': 'la raíz cúbica de',
    'root': 'la raíz de índice',
    'of': 'de',
    'endRoot': 'fin de la raíz',
    'sum': 'la suma',
    'product': 'el producto',
    'integral': 'la integral',
    'from': 'desde',
    'to': 'hasta',
    'limit': 'el límite cuando',
    'open': 'abre paréntesis',
    'close': 'cierra paréntesis',
    'binom': 'sobre',
    'matrix': 'matriz',
    'row': 'fila',
    'column': 'columna',
    'endMatrix': 'fin de la matriz',
    'cases': 'casos',
    'otherwise': 'en otro caso',
    'hat': 'sombrero',
    'bar': 'barra',
    'vec': 'vector',
    'dot': 'punto',
    'tilde': 'tilde',
    'table': 'tabla',
    'endTable': 'fin de la tabla',
    'list': 'lista',
    'item': 'elemento',
    'endList': 'fin de la lista',
    'by': 'por',
  },
);

// DRAFT (2026-10-03): written to match the English table, not yet
// checked by a native reader of French mathematics.
const _french = _Words(
  {
    '+': 'plus',
    '−': 'moins',
    '±': 'plus ou moins',
    '∓': 'moins ou plus',
    '×': 'fois',
    '⋅': 'fois',
    '÷': 'divisé par',
    '∗': 'fois',
    '/': 'sur',
    '=': 'égale',
    '≠': 'différent de',
    '<': 'inférieur à',
    '>': 'supérieur à',
    '≤': 'inférieur ou égal à',
    '≥': 'supérieur ou égal à',
    '≈': 'environ égal à',
    '≡': 'équivalent à',
    '∼': 'semblable à',
    '≅': 'congruent à',
    '∝': 'proportionnel à',
    '∈': 'appartient à',
    '∉': 'n\'appartient pas à',
    '⊂': 'inclus dans',
    '⊆': 'inclus ou égal à',
    '⊃': 'contient',
    '∪': 'union',
    '∩': 'inter',
    '∖': 'privé de',
    '→': 'tend vers',
    '←': 'flèche vers la gauche',
    '⇒': 'implique',
    '⟹': 'implique',
    '⇔': 'si et seulement si',
    '⟺': 'si et seulement si',
    '↦': 'a pour image',
    '∞': 'l\'infini',
    '∂': 'd rond',
    '∇': 'nabla',
    '∀': 'pour tout',
    '∃': 'il existe',
    '∅': 'l\'ensemble vide',
    '¬': 'non',
    '∧': 'et',
    '∨': 'ou',
    '∘': 'rond',
    '…': 'points de suspension',
    '⋯': 'points de suspension',
    '′': 'prime',
    '°': 'degrés',
    '!': 'factorielle',
    ',': 'virgule',
    ';': 'point-virgule',
    ':': 'deux-points',
    '∣': 'divise',
    '∥': 'parallèle à',
    '⊥': 'perpendiculaire à',
    'ℝ': 'les nombres réels',
    'ℕ': 'les entiers naturels',
    'ℤ': 'les entiers relatifs',
    'ℚ': 'les nombres rationnels',
    'ℂ': 'les nombres complexes',
    'α': 'alpha',
    'β': 'bêta',
    'γ': 'gamma',
    'δ': 'delta',
    'ϵ': 'epsilon',
    'ε': 'epsilon',
    'ζ': 'dzêta',
    'η': 'êta',
    'θ': 'thêta',
    'ϑ': 'thêta',
    'ι': 'iota',
    'κ': 'kappa',
    'λ': 'lambda',
    'μ': 'mu',
    'ν': 'nu',
    'ξ': 'xi',
    'π': 'pi',
    'ρ': 'rhô',
    'σ': 'sigma',
    'τ': 'tau',
    'υ': 'upsilon',
    'ϕ': 'phi',
    'φ': 'phi',
    'χ': 'khi',
    'ψ': 'psi',
    'ω': 'oméga',
    'Γ': 'gamma majuscule',
    'Δ': 'delta majuscule',
    'Θ': 'thêta majuscule',
    'Λ': 'lambda majuscule',
    'Ξ': 'xi majuscule',
    'Π': 'pi majuscule',
    'Σ': 'sigma majuscule',
    'Φ': 'phi majuscule',
    'Ψ': 'psi majuscule',
    'Ω': 'oméga majuscule',
  },
  {
    'squared': 'au carré',
    'cubed': 'au cube',
    'power': 'puissance',
    'endPower': 'fin de l\'exposant',
    'sub': 'indice',
    'over': 'sur',
    'fraction': 'la fraction de numérateur',
    'denominator': 'et de dénominateur',
    'endFraction': 'fin de la fraction',
    'sqrt': 'la racine carrée de',
    'cbrt': 'la racine cubique de',
    'root': 'la racine d\'indice',
    'of': 'de',
    'endRoot': 'fin de la racine',
    'sum': 'la somme',
    'product': 'le produit',
    'integral': 'l\'intégrale',
    'from': 'de',
    'to': 'à',
    'limit': 'la limite quand',
    'open': 'ouvrir la parenthèse',
    'close': 'fermer la parenthèse',
    'binom': 'parmi',
    'matrix': 'matrice',
    'row': 'ligne',
    'column': 'colonne',
    'endMatrix': 'fin de la matrice',
    'cases': 'cas',
    'otherwise': 'sinon',
    'hat': 'chapeau',
    'bar': 'barre',
    'vec': 'vecteur',
    'dot': 'point',
    'tilde': 'tilde',
    'table': 'tableau',
    'endTable': 'fin du tableau',
    'list': 'liste',
    'item': 'élément',
    'endList': 'fin de la liste',
    'by': 'par',
  },
  binomReversed: true,
);

// DRAFT (2026-10-03): written to match the English table, not yet
// checked by a native reader of German mathematics.
const _german = _Words(
  {
    '+': 'plus',
    '−': 'minus',
    '±': 'plus minus',
    '∓': 'minus plus',
    '×': 'mal',
    '⋅': 'mal',
    '÷': 'geteilt durch',
    '∗': 'mal',
    '/': 'durch',
    '=': 'gleich',
    '≠': 'ungleich',
    '<': 'kleiner als',
    '>': 'größer als',
    '≤': 'kleiner oder gleich',
    '≥': 'größer oder gleich',
    '≈': 'ungefähr gleich',
    '≡': 'äquivalent zu',
    '∼': 'ähnlich',
    '≅': 'kongruent zu',
    '∝': 'proportional zu',
    '∈': 'Element von',
    '∉': 'nicht Element von',
    '⊂': 'Teilmenge von',
    '⊆': 'Teilmenge oder gleich',
    '⊃': 'Obermenge von',
    '∪': 'vereinigt',
    '∩': 'geschnitten',
    '∖': 'ohne',
    '→': 'gegen',
    '←': 'Pfeil nach links',
    '⇒': 'daraus folgt',
    '⟹': 'daraus folgt',
    '⇔': 'genau dann, wenn',
    '⟺': 'genau dann, wenn',
    '↦': 'wird abgebildet auf',
    '∞': 'unendlich',
    '∂': 'partiell d',
    '∇': 'Nabla',
    '∀': 'für alle',
    '∃': 'es existiert',
    '∅': 'die leere Menge',
    '¬': 'nicht',
    '∧': 'und',
    '∨': 'oder',
    '∘': 'verkettet mit',
    '…': 'Punkt Punkt Punkt',
    '⋯': 'Punkt Punkt Punkt',
    '′': 'Strich',
    '°': 'Grad',
    '!': 'Fakultät',
    ',': 'Komma',
    ';': 'Semikolon',
    ':': 'Doppelpunkt',
    '∣': 'teilt',
    '∥': 'parallel zu',
    '⊥': 'senkrecht auf',
    'ℝ': 'die reellen Zahlen',
    'ℕ': 'die natürlichen Zahlen',
    'ℤ': 'die ganzen Zahlen',
    'ℚ': 'die rationalen Zahlen',
    'ℂ': 'die komplexen Zahlen',
    'α': 'Alpha',
    'β': 'Beta',
    'γ': 'Gamma',
    'δ': 'Delta',
    'ϵ': 'Epsilon',
    'ε': 'Epsilon',
    'ζ': 'Zeta',
    'η': 'Eta',
    'θ': 'Theta',
    'ϑ': 'Theta',
    'ι': 'Iota',
    'κ': 'Kappa',
    'λ': 'Lambda',
    'μ': 'My',
    'ν': 'Ny',
    'ξ': 'Xi',
    'π': 'Pi',
    'ρ': 'Rho',
    'σ': 'Sigma',
    'τ': 'Tau',
    'υ': 'Ypsilon',
    'ϕ': 'Phi',
    'φ': 'Phi',
    'χ': 'Chi',
    'ψ': 'Psi',
    'ω': 'Omega',
    'Γ': 'großes Gamma',
    'Δ': 'großes Delta',
    'Θ': 'großes Theta',
    'Λ': 'großes Lambda',
    'Ξ': 'großes Xi',
    'Π': 'großes Pi',
    'Σ': 'großes Sigma',
    'Φ': 'großes Phi',
    'Ψ': 'großes Psi',
    'Ω': 'großes Omega',
  },
  {
    'squared': 'Quadrat',
    'cubed': 'hoch drei',
    'power': 'hoch',
    'endPower': 'Ende des Exponenten',
    'sub': 'Index',
    'over': 'durch',
    'fraction': 'der Bruch mit Zähler',
    'denominator': 'und Nenner',
    'endFraction': 'Ende des Bruchs',
    'sqrt': 'die Quadratwurzel aus',
    'cbrt': 'die dritte Wurzel aus',
    'root': 'die Wurzel vom Grad',
    'of': 'aus',
    'endRoot': 'Ende der Wurzel',
    'sum': 'die Summe',
    'product': 'das Produkt',
    'integral': 'das Integral',
    'from': 'von',
    'to': 'bis',
    'limit': 'der Grenzwert für',
    'open': 'Klammer auf',
    'close': 'Klammer zu',
    'binom': 'über',
    'matrix': 'Matrix',
    'row': 'Zeile',
    'column': 'Spalte',
    'endMatrix': 'Ende der Matrix',
    'cases': 'Fallunterscheidung',
    'otherwise': 'sonst',
    'hat': 'Dach',
    'bar': 'quer',
    'vec': 'Vektor',
    'dot': 'Punkt',
    'tilde': 'Tilde',
    'table': 'Tabelle',
    'endTable': 'Ende der Tabelle',
    'list': 'Liste',
    'item': 'Punkt',
    'endList': 'Ende der Liste',
    'by': 'mal',
  },
);

// DRAFT (2026-10-03): written to match the English table, not yet
// checked by a native reader of Portuguese mathematics.
const _portuguese = _Words(
  {
    '+': 'mais',
    '−': 'menos',
    '±': 'mais ou menos',
    '∓': 'menos ou mais',
    '×': 'vezes',
    '⋅': 'vezes',
    '÷': 'dividido por',
    '∗': 'vezes',
    '/': 'sobre',
    '=': 'igual a',
    '≠': 'diferente de',
    '<': 'menor que',
    '>': 'maior que',
    '≤': 'menor ou igual a',
    '≥': 'maior ou igual a',
    '≈': 'aproximadamente igual a',
    '≡': 'equivalente a',
    '∼': 'semelhante a',
    '≅': 'congruente a',
    '∝': 'proporcional a',
    '∈': 'pertence a',
    '∉': 'não pertence a',
    '⊂': 'está contido em',
    '⊆': 'está contido ou é igual a',
    '⊃': 'contém',
    '∪': 'união',
    '∩': 'interseção',
    '∖': 'menos',
    '→': 'tende a',
    '←': 'seta para a esquerda',
    '⇒': 'implica',
    '⟹': 'implica',
    '⇔': 'se e somente se',
    '⟺': 'se e somente se',
    '↦': 'é levado em',
    '∞': 'infinito',
    '∂': 'parcial',
    '∇': 'nabla',
    '∀': 'para todo',
    '∃': 'existe',
    '∅': 'o conjunto vazio',
    '¬': 'não',
    '∧': 'e',
    '∨': 'ou',
    '∘': 'composta com',
    '…': 'reticências',
    '⋯': 'reticências',
    '′': 'linha',
    '°': 'graus',
    '!': 'fatorial',
    ',': 'vírgula',
    ';': 'ponto e vírgula',
    ':': 'dois pontos',
    '∣': 'divide',
    '∥': 'paralela a',
    '⊥': 'perpendicular a',
    'ℝ': 'os números reais',
    'ℕ': 'os números naturais',
    'ℤ': 'os números inteiros',
    'ℚ': 'os números racionais',
    'ℂ': 'os números complexos',
    'α': 'alfa',
    'β': 'beta',
    'γ': 'gama',
    'δ': 'delta',
    'ϵ': 'épsilon',
    'ε': 'épsilon',
    'ζ': 'zeta',
    'η': 'eta',
    'θ': 'teta',
    'ϑ': 'teta',
    'ι': 'iota',
    'κ': 'capa',
    'λ': 'lambda',
    'μ': 'mi',
    'ν': 'ni',
    'ξ': 'csi',
    'π': 'pi',
    'ρ': 'rô',
    'σ': 'sigma',
    'τ': 'tau',
    'υ': 'úpsilon',
    'ϕ': 'fi',
    'φ': 'fi',
    'χ': 'qui',
    'ψ': 'psi',
    'ω': 'ômega',
    'Γ': 'gama maiúsculo',
    'Δ': 'delta maiúsculo',
    'Θ': 'teta maiúsculo',
    'Λ': 'lambda maiúsculo',
    'Ξ': 'csi maiúsculo',
    'Π': 'pi maiúsculo',
    'Σ': 'sigma maiúsculo',
    'Φ': 'fi maiúsculo',
    'Ψ': 'psi maiúsculo',
    'Ω': 'ômega maiúsculo',
  },
  {
    'squared': 'ao quadrado',
    'cubed': 'ao cubo',
    'power': 'elevado a',
    'endPower': 'fim do expoente',
    'sub': 'índice',
    'over': 'sobre',
    'fraction': 'a fração com numerador',
    'denominator': 'e denominador',
    'endFraction': 'fim da fração',
    'sqrt': 'a raiz quadrada de',
    'cbrt': 'a raiz cúbica de',
    'root': 'a raiz de índice',
    'of': 'de',
    'endRoot': 'fim da raiz',
    'sum': 'a soma',
    'product': 'o produto',
    'integral': 'a integral',
    'from': 'de',
    'to': 'até',
    'limit': 'o limite quando',
    'open': 'abre parênteses',
    'close': 'fecha parênteses',
    'binom': 'sobre',
    'matrix': 'matriz',
    'row': 'linha',
    'column': 'coluna',
    'endMatrix': 'fim da matriz',
    'cases': 'casos',
    'otherwise': 'caso contrário',
    'hat': 'chapéu',
    'bar': 'barra',
    'vec': 'vetor',
    'dot': 'ponto',
    'tilde': 'til',
    'table': 'tabela',
    'endTable': 'fim da tabela',
    'list': 'lista',
    'item': 'item',
    'endList': 'fim da lista',
    'by': 'por',
  },
);

// DRAFT (2026-10-03): written to match the English table, not yet
// checked by a native reader of Bengali mathematics.
const _bengali = _Words(
  {
    '+': 'যোগ',
    '−': 'বিয়োগ',
    '±': 'যোগ বিয়োগ',
    '∓': 'বিয়োগ যোগ',
    '×': 'গুণ',
    '⋅': 'গুণ',
    '÷': 'ভাগ',
    '∗': 'গুণ',
    '/': 'ভাগ',
    '=': 'সমান',
    '≠': 'সমান নয়',
    '<': 'ছোট',
    '>': 'বড়',
    '≤': 'ছোট বা সমান',
    '≥': 'বড় বা সমান',
    '≈': 'প্রায় সমান',
    '≡': 'সমতুল্য',
    '∼': 'সদৃশ',
    '≅': 'সর্বসম',
    '∝': 'সমানুপাতিক',
    '∈': 'এর উপাদান',
    '∉': 'এর উপাদান নয়',
    '⊂': 'এর উপসেট',
    '⊆': 'এর উপসেট বা সমান',
    '⊃': 'এর অধিসেট',
    '∪': 'সংযোগ',
    '∩': 'ছেদ',
    '∖': 'বাদে',
    '→': 'অভিমুখী',
    '←': 'বাম তীর',
    '⇒': 'নির্দেশ করে',
    '⟹': 'নির্দেশ করে',
    '⇔': 'যদি এবং কেবল যদি',
    '⟺': 'যদি এবং কেবল যদি',
    '↦': 'প্রতিচিত্রিত হয়',
    '∞': 'অসীম',
    '∂': 'আংশিক',
    '∇': 'ন্যাবলা',
    '∀': 'সকলের জন্য',
    '∃': 'অস্তিত্ব আছে',
    '∅': 'ফাঁকা সেট',
    '¬': 'নয়',
    '∧': 'এবং',
    '∨': 'অথবা',
    '∘': 'যৌগিক',
    '…': 'ইত্যাদি',
    '⋯': 'ইত্যাদি',
    '′': 'প্রাইম',
    '°': 'ডিগ্রি',
    '!': 'ফ্যাক্টোরিয়াল',
    ',': 'কমা',
    ';': 'সেমিকোলন',
    ':': 'কোলন',
    '∣': 'ভাগ করে',
    '∥': 'সমান্তরাল',
    '⊥': 'লম্ব',
    'ℝ': 'বাস্তব সংখ্যা',
    'ℕ': 'স্বাভাবিক সংখ্যা',
    'ℤ': 'পূর্ণসংখ্যা',
    'ℚ': 'মূলদ সংখ্যা',
    'ℂ': 'জটিল সংখ্যা',
    'α': 'আলফা',
    'β': 'বিটা',
    'γ': 'গামা',
    'δ': 'ডেল্টা',
    'ϵ': 'এপসাইলন',
    'ε': 'এপসাইলন',
    'ζ': 'জিটা',
    'η': 'ইটা',
    'θ': 'থিটা',
    'ϑ': 'থিটা',
    'ι': 'আয়োটা',
    'κ': 'কাপা',
    'λ': 'ল্যামডা',
    'μ': 'মিউ',
    'ν': 'নিউ',
    'ξ': 'জাই',
    'π': 'পাই',
    'ρ': 'রো',
    'σ': 'সিগমা',
    'τ': 'টাউ',
    'υ': 'আপসাইলন',
    'ϕ': 'ফাই',
    'φ': 'ফাই',
    'χ': 'কাই',
    'ψ': 'সাই',
    'ω': 'ওমেগা',
    'Γ': 'বড় হাতের গামা',
    'Δ': 'বড় হাতের ডেল্টা',
    'Θ': 'বড় হাতের থিটা',
    'Λ': 'বড় হাতের ল্যামডা',
    'Ξ': 'বড় হাতের জাই',
    'Π': 'বড় হাতের পাই',
    'Σ': 'বড় হাতের সিগমা',
    'Φ': 'বড় হাতের ফাই',
    'Ψ': 'বড় হাতের সাই',
    'Ω': 'বড় হাতের ওমেগা',
  },
  {
    'squared': 'এর বর্গ',
    'cubed': 'এর ঘন',
    'power': 'এর ঘাত',
    'endPower': 'ঘাত শেষ',
    'sub': 'সাব',
    'over': 'ভাগ',
    'fraction': 'ভগ্নাংশ, লব',
    'denominator': 'এবং হর',
    'endFraction': 'ভগ্নাংশ শেষ',
    'sqrt': 'এর বর্গমূল',
    'cbrt': 'এর ঘনমূল',
    'root': 'এর মূল, সূচক',
    'of': 'এর',
    'endRoot': 'মূল শেষ',
    'sum': 'যোগফল',
    'product': 'গুণফল',
    'integral': 'সমাকলন',
    'from': 'থেকে',
    'to': 'পর্যন্ত',
    'limit': 'সীমা, যখন',
    'open': 'বন্ধনী শুরু',
    'close': 'বন্ধনী শেষ',
    'binom': 'চয়ন',
    'matrix': 'ম্যাট্রিক্স',
    'row': 'সারি',
    'column': 'কলাম',
    'endMatrix': 'ম্যাট্রিক্স শেষ',
    'cases': 'ক্ষেত্রসমূহ',
    'otherwise': 'অন্যথায়',
    'hat': 'হ্যাট',
    'bar': 'বার',
    'vec': 'ভেক্টর',
    'dot': 'ডট',
    'tilde': 'টিল্ডা',
    'table': 'সারণি',
    'endTable': 'সারণি শেষ',
    'list': 'তালিকা',
    'item': 'বিষয়',
    'endList': 'তালিকা শেষ',
    'by': 'বাই',
  },
  postpositional: true,
);

// DRAFT (2026-10-03): written to match the English table, not yet
// checked by a native reader of Hindi mathematics.
const _hindi = _Words(
  {
    '+': 'धन',
    '−': 'ऋण',
    '±': 'धन ऋण',
    '∓': 'ऋण धन',
    '×': 'गुणा',
    '⋅': 'गुणा',
    '÷': 'भाग',
    '∗': 'गुणा',
    '/': 'बटा',
    '=': 'बराबर',
    '≠': 'बराबर नहीं',
    '<': 'से छोटा',
    '>': 'से बड़ा',
    '≤': 'से छोटा या बराबर',
    '≥': 'से बड़ा या बराबर',
    '≈': 'लगभग बराबर',
    '≡': 'सर्वसम',
    '∼': 'समरूप',
    '≅': 'सर्वांगसम',
    '∝': 'समानुपाती',
    '∈': 'का अवयव',
    '∉': 'का अवयव नहीं',
    '⊂': 'का उपसमुच्चय',
    '⊆': 'का उपसमुच्चय या बराबर',
    '⊃': 'का अधिसमुच्चय',
    '∪': 'सम्मिलन',
    '∩': 'प्रतिच्छेदन',
    '∖': 'अंतर',
    '→': 'की ओर',
    '←': 'बायाँ तीर',
    '⇒': 'तात्पर्य',
    '⟹': 'तात्पर्य',
    '⇔': 'यदि और केवल यदि',
    '⟺': 'यदि और केवल यदि',
    '↦': 'पर प्रतिचित्रित',
    '∞': 'अनंत',
    '∂': 'आंशिक',
    '∇': 'नाबला',
    '∀': 'सभी के लिए',
    '∃': 'अस्तित्व है',
    '∅': 'रिक्त समुच्चय',
    '¬': 'नहीं',
    '∧': 'और',
    '∨': 'या',
    '∘': 'संयुक्त',
    '…': 'इत्यादि',
    '⋯': 'इत्यादि',
    '′': 'प्राइम',
    '°': 'अंश',
    '!': 'क्रमगुणित',
    ',': 'अल्पविराम',
    ';': 'अर्धविराम',
    ':': 'कोलन',
    '∣': 'विभाजित करता है',
    '∥': 'समांतर',
    '⊥': 'लंब',
    'ℝ': 'वास्तविक संख्याएँ',
    'ℕ': 'प्राकृत संख्याएँ',
    'ℤ': 'पूर्णांक',
    'ℚ': 'परिमेय संख्याएँ',
    'ℂ': 'सम्मिश्र संख्याएँ',
    'α': 'अल्फा',
    'β': 'बीटा',
    'γ': 'गामा',
    'δ': 'डेल्टा',
    'ϵ': 'एप्सिलॉन',
    'ε': 'एप्सिलॉन',
    'ζ': 'ज़ीटा',
    'η': 'ईटा',
    'θ': 'थीटा',
    'ϑ': 'थीटा',
    'ι': 'आयोटा',
    'κ': 'कप्पा',
    'λ': 'लैम्डा',
    'μ': 'म्यू',
    'ν': 'न्यू',
    'ξ': 'ज़ाई',
    'π': 'पाई',
    'ρ': 'रो',
    'σ': 'सिग्मा',
    'τ': 'टाउ',
    'υ': 'अप्सिलॉन',
    'ϕ': 'फ़ाई',
    'φ': 'फ़ाई',
    'χ': 'काई',
    'ψ': 'साई',
    'ω': 'ओमेगा',
    'Γ': 'बड़ा गामा',
    'Δ': 'बड़ा डेल्टा',
    'Θ': 'बड़ा थीटा',
    'Λ': 'बड़ा लैम्डा',
    'Ξ': 'बड़ा ज़ाई',
    'Π': 'बड़ा पाई',
    'Σ': 'बड़ा सिग्मा',
    'Φ': 'बड़ा फ़ाई',
    'Ψ': 'बड़ा साई',
    'Ω': 'बड़ा ओमेगा',
  },
  {
    'squared': 'का वर्ग',
    'cubed': 'का घन',
    'power': 'की घात',
    'endPower': 'घात समाप्त',
    'sub': 'पादांक',
    'over': 'बटा',
    'fraction': 'भिन्न, अंश',
    'denominator': 'और हर',
    'endFraction': 'भिन्न समाप्त',
    'sqrt': 'का वर्गमूल',
    'cbrt': 'का घनमूल',
    'root': 'का मूल, घातांक',
    'of': 'का',
    'endRoot': 'मूल समाप्त',
    'sum': 'योग',
    'product': 'गुणनफल',
    'integral': 'समाकल',
    'from': 'से',
    'to': 'तक',
    'limit': 'सीमा, जब',
    'open': 'कोष्ठक खुला',
    'close': 'कोष्ठक बंद',
    'binom': 'चयन',
    'matrix': 'आव्यूह',
    'row': 'पंक्ति',
    'column': 'स्तंभ',
    'endMatrix': 'आव्यूह समाप्त',
    'cases': 'स्थितियाँ',
    'otherwise': 'अन्यथा',
    'hat': 'हैट',
    'bar': 'बार',
    'vec': 'सदिश',
    'dot': 'बिंदु',
    'tilde': 'टिल्डा',
    'table': 'तालिका',
    'endTable': 'तालिका समाप्त',
    'list': 'सूची',
    'item': 'मद',
    'endList': 'सूची समाप्त',
    'by': 'गुणा',
  },
  postpositional: true,
);

final class _Speaker {
  _Speaker(this.w, this.verbosity);

  final _Words w;
  final SpeechVerbosity verbosity;
  final List<String> _out = [];

  String result() => _out
      .where((s) => s.isNotEmpty)
      .join(' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  void say(String s) => _out.add(s);

  /// How [symbol] is spoken: the language's own word, then (in English)
  /// its Unicode character name, then the symbol itself.
  String _name(String symbol) =>
      w.symbols[symbol] ??
      (identical(w, _english) ? unicodeSpeechNames[symbol] : null) ??
      symbol;

  String p(String key) => w.phrases[key] ?? key;

  void nodes(List<MathNode> ns) => ns.forEach(node);

  /// Whether a node is short enough to read without announcing its end.
  bool _simple(MathNode n) {
    if (verbosity == SpeechVerbosity.brief) return true;
    if (n is SymbolNode || n is TextNode) return true;
    if (verbosity == SpeechVerbosity.verbose) return false;
    if (n is RowNode) {
      final inner = n.nodes;
      if (inner.isEmpty) return true;
      if (inner.every((e) => e is SymbolNode && e.atom.name == 'ord')) {
        return inner.length <= 3;
      }
      return inner.length == 1 && _simple(inner.single);
    }
    return false;
  }

  void node(MathNode n) {
    switch (n) {
      case RowNode(:final nodes):
        this.nodes(nodes);
      case SymbolNode(:final text):
        say(_name(text));
      case TextNode(:final text):
        say(text.trim());
      case SpaceNode() || BreakNode() || LineBreakNode() || CellColorNode():
        break;
      case FracNode(:final numerator, :final denominator, :final hasBar):
        if (!hasBar && n.leftDelim == '(') {
          node(w.binomReversed ? denominator : numerator);
          say(p('binom'));
          node(w.binomReversed ? numerator : denominator);
        } else if (_simple(numerator) && _simple(denominator)) {
          node(numerator);
          say(p('over'));
          node(denominator);
        } else {
          say(p('fraction'));
          node(numerator);
          say(p('denominator'));
          node(denominator);
          say(p('endFraction'));
        }
      case ScriptsNode(:final base, :final sub, :final sup):
        if (base is OpNode) {
          _operator(base, sub, sup);
          return;
        }
        if (base != null) node(base);
        if (sub != null) {
          say(p('sub'));
          node(sub);
        }
        if (sup != null) _power(sup);
      case SqrtNode(:final body, :final index) when w.postpositional:
        // "x এর বর্গমূল": the radicand, then the root (and its index).
        node(body);
        if (index == null) {
          say(p('sqrt'));
        } else if (_text(index) == '3') {
          say(p('cbrt'));
        } else {
          say(p('root'));
          node(index);
        }
      case SqrtNode(:final body, :final index):
        if (index == null) {
          say(p('sqrt'));
        } else if (_text(index) == '3') {
          say(p('cbrt'));
        } else {
          say(p('root'));
          node(index);
          say(p('of'));
        }
        node(body);
        if (!_simple(body)) say(p('endRoot'));
      case OpNode():
        _operator(n, null, null);
      case LeftRightNode(:final body, :final left):
        if (left == '(' || left == '[') say(p('open'));
        node(body);
        if (left == '(' || left == '[') say(p('close'));
      case MiddleNode(:final delim):
        say(_name(delim));
      case DelimSizeNode(:final delim):
        if (delim == '(' || delim == '[') say(p('open'));
        if (delim == ')' || delim == ']') say(p('close'));
      case AccentNode(:final base, :final accent):
        node(base);
        final word = switch (accent) {
          '^' => p('hat'),
          'ˉ' => p('bar'),
          '⃗' || '→' => p('vec'),
          '˙' => p('dot'),
          '~' => p('tilde'),
          _ => '',
        };
        say(word);
      case ArrayNode(:final rows, :final arrayKind, :final environment):
        if (arrayKind == ArrayKind.cases) {
          say(p('cases'));
          for (final r in rows) {
            for (final c in r.cells) {
              node(c);
            }
          }
          return;
        }
        final env = environment;
        if (const {'itemize', 'enumerate', 'description'}.contains(env)) {
          // Each item: its label (a mark is read as "item"), then its text.
          say(p('list'));
          for (final r in rows) {
            if (r.cells.length > 1) {
              final label = r.cells.first;
              final mark = label is RowNode && label.nodes.isEmpty
                  ? null
                  : _isListMark(label);
              if (mark == true) {
                say(p('item'));
              } else if (mark == false) {
                node(label);
              }
            }
            for (final c in r.cells.skip(r.cells.length > 1 ? 1 : 0)) {
              node(c);
            }
          }
          say(p('endList'));
          return;
        }
        if (env == 'tabular' || env == 'table' || env == 'table*') {
          say(p('table'));
          for (var i = 0; i < rows.length; i++) {
            say('${p('row')} ${i + 1}');
            for (final c in rows[i].cells) {
              node(c);
            }
          }
          say(p('endTable'));
          return;
        }
        if (arrayKind == ArrayKind.matrix || arrayKind == ArrayKind.array) {
          final cols = rows.fold(
            0,
            (m, r) => r.cells.length > m ? r.cells.length : m,
          );
          say('${rows.length} ${p('by')} $cols ${p('matrix')}');
          for (var i = 0; i < rows.length; i++) {
            say('${p('row')} ${i + 1}');
            for (final c in rows[i].cells) {
              node(c);
            }
          }
          say(p('endMatrix'));
          return;
        }
        for (final r in rows) {
          for (final c in r.cells) {
            node(c);
          }
        }
      case StyleNode(:final body) || SizeNode(:final body):
        node(body);
      case FontNode(:final body) ||
          ColorNode(:final body) ||
          ClassNode(:final body) ||
          LinkNode(:final body) ||
          HtmlNode(:final body) ||
          EncloseNode(:final body) ||
          SmashNode(:final body) ||
          LapNode(:final body) ||
          ReflectNode(:final body) ||
          RaiseNode(:final body) ||
          VCenterNode(:final body) ||
          LineNode(:final body) ||
          BraceNode(:final body) ||
          MultiColumnNode(:final body) ||
          MultiRowNode(:final body):
        node(body);
      case TextGroupNode(:final body):
        node(body);
      case OverUnderNode(:final base, :final over, :final under):
        node(base);
        if (over != null) node(over);
        if (under != null) node(under);
      case ExtArrowNode(:final above, :final below):
        say(_name('→'));
        if (above != null) node(above);
        if (below != null) node(below);
      case MathChoiceNode(:final display):
        node(display);
      case PhantomNode() || IncompleteNode() || ErrorNode():
        break;
      case VerbNode(:final text):
        say(text);
      case TagNode(:final body):
        node(body);
      case RefNode(:final name):
        say(name);
      case GraphicsNode(:final alt):
        say(alt ?? '');
      case CdArrowNode():
        say(_name('→'));
      case DiagramNode():
        _diagram(n);
      case ProofTreeNode():
        _proofTree(n);
      case RuleNode():
        break;
    }
  }

  void _power(MathNode sup) {
    final t = _text(sup);
    if (t == '2') {
      say(p('squared'));
    } else if (t == '3') {
      say(p('cubed'));
    } else if (_simple(sup)) {
      say(p('power'));
      node(sup);
    } else {
      say(p('power'));
      node(sup);
      say(p('endPower'));
    }
  }

  void _operator(OpNode op, MathNode? sub, MathNode? sup) {
    final body = op.body;
    final sym = body is SymbolNode ? body.text : null;
    final name = switch (sym) {
      '∑' => p('sum'),
      '∏' => p('product'),
      '∫' || '∬' || '∭' || '∮' => p('integral'),
      _ => null,
    };
    if (name != null) {
      say(name);
      if (sub != null) {
        if (!w.postpositional) say(p('from'));
        node(sub);
        if (w.postpositional) say(p('from'));
      }
      if (sup != null) {
        if (!w.postpositional) say(p('to'));
        node(sup);
        if (w.postpositional) say(p('to'));
      }
      if (name != p('integral')) say(p('of'));
      return;
    }
    if (op.command == r'\lim' && sub != null) {
      say(p('limit'));
      node(sub);
      say(p('of'));
      return;
    }
    // Named operators (sin, log, …) are read by name.
    final text = _text(body);
    say(
      text.isEmpty
          ? (op.command ?? '').replaceAll(r'\', '')
          : (body is SymbolNode ? _name(text) : text),
    );
    if (sub != null) {
      say(p('sub'));
      node(sub);
    }
    if (sup != null) _power(sup);
  }

  /// The plain text of a node made of symbols, or ''.
  static String _text(MathNode n) {
    if (n is SymbolNode) return n.text;
    if (n is RowNode) return n.nodes.map(_text).join();
    return '';
  }
}

/// Whether a list label is a mark (•, –, ∗, ·) rather than words.
bool _isListMark(MathNode label) {
  final b = StringBuffer();
  void walk(MathNode n) {
    if (n is TextNode) b.write(n.text);
    for (final (_, child) in n.slots) {
      if (child != null) walk(child);
    }
  }

  walk(label);
  return const {'•', '–', '∗', '·'}.contains(b.toString().trim());
}

/// Words for diagrams and proof trees, by language. English is the
/// fallback; the others are DRAFT (2026-10-04), written to match the
/// English, not yet checked by native readers.
const Map<String, Map<String, String>> _diagramWords = {
  'english': {
    'diagram': 'commutative diagram with',
    'object': 'object',
    'objects': 'objects',
    'arrow': 'arrow',
    'arrows': 'arrows',
    'from': 'from',
    'to': 'to',
    'labelled': 'labelled',
    'endDiagram': 'end diagram',
    'proof': 'proof tree',
    'infer': 'infer',
    'and': 'and',
    'by': 'by',
    'endProof': 'end proof tree',
  },
  'arabic': {
    'diagram': 'مخطط تبادلي فيه',
    'object': 'كائن',
    'objects': 'كائنات',
    'arrow': 'سهم',
    'arrows': 'أسهم',
    'from': 'من',
    'to': 'إلى',
    'labelled': 'بالتسمية',
    'endDiagram': 'نهاية المخطط',
    'proof': 'شجرة برهان',
    'infer': 'نستنتج',
    'and': 'و',
    'by': 'بقاعدة',
    'endProof': 'نهاية شجرة البرهان',
  },
  'spanish': {
    'diagram': 'diagrama conmutativo con',
    'object': 'objeto',
    'objects': 'objetos',
    'arrow': 'flecha',
    'arrows': 'flechas',
    'from': 'de',
    'to': 'a',
    'labelled': 'con etiqueta',
    'endDiagram': 'fin del diagrama',
    'proof': 'árbol de prueba',
    'infer': 'se infiere',
    'and': 'y',
    'by': 'por',
    'endProof': 'fin del árbol de prueba',
  },
  'french': {
    'diagram': 'diagramme commutatif avec',
    'object': 'objet',
    'objects': 'objets',
    'arrow': 'flèche',
    'arrows': 'flèches',
    'from': 'de',
    'to': 'vers',
    'labelled': 'étiquetée',
    'endDiagram': 'fin du diagramme',
    'proof': 'arbre de preuve',
    'infer': 'on déduit',
    'and': 'et',
    'by': 'par',
    'endProof': 'fin de l’arbre de preuve',
  },
  'german': {
    'diagram': 'kommutatives Diagramm mit',
    'object': 'Objekt',
    'objects': 'Objekten',
    'arrow': 'Pfeil',
    'arrows': 'Pfeilen',
    'from': 'von',
    'to': 'nach',
    'labelled': 'beschriftet',
    'endDiagram': 'Ende des Diagramms',
    'proof': 'Beweisbaum',
    'infer': 'folgt',
    'and': 'und',
    'by': 'nach',
    'endProof': 'Ende des Beweisbaums',
  },
  'portuguese': {
    'diagram': 'diagrama comutativo com',
    'object': 'objeto',
    'objects': 'objetos',
    'arrow': 'seta',
    'arrows': 'setas',
    'from': 'de',
    'to': 'para',
    'labelled': 'rotulada',
    'endDiagram': 'fim do diagrama',
    'proof': 'árvore de prova',
    'infer': 'infere-se',
    'and': 'e',
    'by': 'por',
    'endProof': 'fim da árvore de prova',
  },
  'bengali': {
    'diagram': 'বিনিময়যোগ্য চিত্র, যাতে',
    'object': 'টি বস্তু',
    'objects': 'টি বস্তু',
    'arrow': 'টি তীর',
    'arrows': 'টি তীর',
    'from': 'থেকে',
    'to': 'পর্যন্ত',
    'labelled': 'নাম',
    'endDiagram': 'চিত্র শেষ',
    'proof': 'প্রমাণ বৃক্ষ',
    'infer': 'সিদ্ধান্ত',
    'and': 'এবং',
    'by': 'নিয়ম',
    'endProof': 'প্রমাণ বৃক্ষ শেষ',
  },
  'hindi': {
    'diagram': 'क्रमविनिमेय आरेख, जिसमें',
    'object': 'वस्तु',
    'objects': 'वस्तुएँ',
    'arrow': 'तीर',
    'arrows': 'तीर',
    'from': 'से',
    'to': 'तक',
    'labelled': 'नाम',
    'endDiagram': 'आरेख समाप्त',
    'proof': 'प्रमाण वृक्ष',
    'infer': 'निष्कर्ष',
    'and': 'और',
    'by': 'नियम',
    'endProof': 'प्रमाण वृक्ष समाप्त',
  },
};

extension on _Speaker {
  String _dw(String key) {
    final language = switch (w) {
      _ when identical(w, _arabic) => 'arabic',
      _ when identical(w, _spanish) => 'spanish',
      _ when identical(w, _french) => 'french',
      _ when identical(w, _german) => 'german',
      _ when identical(w, _portuguese) => 'portuguese',
      _ when identical(w, _bengali) => 'bengali',
      _ when identical(w, _hindi) => 'hindi',
      _ => 'english',
    };
    return _diagramWords[language]?[key] ?? _diagramWords['english']![key]!;
  }

  static bool _empty(MathNode n) =>
      n is RowNode && n.nodes.every((c) => c is SpaceNode);

  /// "commutative diagram with 4 objects and 4 arrows: from A to B
  /// labelled f, …, end diagram".
  void _diagram(DiagramNode n) {
    final objects = [
      for (final r in n.rows)
        for (final c in r)
          if (!_empty(c)) c,
    ].length;
    final drawn = [
      for (final a in n.arrows)
        if (a.drawn && (a.rowOffset != 0 || a.columnOffset != 0)) a,
    ];
    say(
      '${_dw('diagram')} $objects ${_dw(objects == 1 ? 'object' : 'objects')} '
      '${_dw('and')} ${drawn.length} '
      '${_dw(drawn.length == 1 ? 'arrow' : 'arrows')}',
    );
    MathNode? cell(int r, int c) =>
        r >= 0 && r < n.rows.length && c >= 0 && c < n.rows[r].length
        ? n.rows[r][c]
        : null;
    for (final a in drawn) {
      final from = cell(a.fromRow, a.fromColumn);
      final to = cell(a.toRow, a.toColumn);
      say(_dw('from'));
      if (from != null) node(from);
      say(_dw('to'));
      if (to != null) node(to);
      for (final l in a.labels) {
        say(_dw('labelled'));
        node(l.body);
      }
    }
    say(_dw('endDiagram'));
  }

  /// "proof tree: from A and B infer C by R, …, end proof tree": each
  /// inference in the order written, after the inferences above it.
  void _proofTree(ProofTreeNode n) {
    say(_dw('proof'));
    void formula(ProofStep s) {
      if (s.beforeCenter != null) node(s.beforeCenter!);
      node(s.conclusion);
    }

    void step(ProofStep s) {
      s.premises.forEach(step);
      if (s.premises.isEmpty) return;
      say(_dw('from'));
      for (final (i, p) in s.premises.indexed) {
        if (i > 0) say(_dw('and'));
        formula(p);
      }
      say(_dw('infer'));
      formula(s);
      final label = s.rightLabel ?? s.leftLabel;
      if (label != null) {
        say(_dw('by'));
        node(label);
      }
    }

    for (final r in n.roots) {
      if (r.premises.isEmpty) formula(r);
      step(r);
    }
    say(_dw('endProof'));
  }
}
