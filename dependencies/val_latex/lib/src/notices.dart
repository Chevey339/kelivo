/// Work by others that a package contains, and the notice its licence
/// asks to go with it.
///
/// `val_latex_flutter` adds these to Flutter's licence page
/// (`LicenseRegistry`) the first time it paints a formula, so apps show
/// them with the rest. Each package's `THIRD_PARTY_NOTICES.md` lists the
/// same.
final class ThirdPartyNotice {
  /// Creates a notice.
  const ThirdPartyNotice({
    required this.name,
    required this.usedFor,
    required this.text,
  });

  /// The work, e.g. `HarfBuzz`.
  final String name;

  /// What the package uses it for.
  final String usedFor;

  /// The copyright and licence text, as its licence asks.
  final String text;
}
