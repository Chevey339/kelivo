/// Only split new input. Stored keywords and regex patterns can contain commas.
List<String> addWorldBookKeywords(
  List<String> existing,
  String input, {
  required bool useRegex,
}) {
  final parts = useRegex ? [input] : input.split(RegExp('[,，]'));
  final additions = parts
      .map((part) => part.trim())
      .where((keyword) => keyword.isNotEmpty);
  if (additions.isEmpty) return existing;
  return {...existing, ...additions}.toList();
}
