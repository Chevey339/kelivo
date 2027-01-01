`markdown_wallpaper.jpg` is the unchanged `bg/sat.jpg` from the supplied
`kelivo-md-bg` visual reference (the prototype credits picsum.photos).
It is used only by deterministic widget goldens, not bundled as an app asset.

`pair.heic` and `grid.heic` are synthetic blue and yellow halves, 192×96
pixels, encoded with heif-enc as one image and as two 96×96 tiles respectively.
`miaf.heic.jpg` changes the grid's major brand to `miaf`, retaining its
compatible HEIC brand and giving it a misleading JPEG filename.
`rotated.heic` uses a quarter-turn container transform and `odd.heic` has a
175×89 clean aperture. `grid-alpha.heic` is a two-tile photo with hidden RGB
under a transparent half. `resize-alpha.heic` alternates opaque white and
transparent black columns. `partial-alpha.heic` contains a uniform
half-transparent color for the editor's premultiplied pixel path.

`sequence.heics` is a two-frame sequence of solid 96×96 blue and yellow
images made with `heif-enc -S`. With compression of transparent and animated
images enabled, only the first frame should be sent.

On macOS run `flutter test test/utils/heif_upload_test.dart test/core/services/media/heif_reference_test.dart`
to exercise the platform decoder and generation store. With opt-in enabled,
a decoder that discards auxiliary alpha must produce a recoverable failure.

Run the Linux pixel tests with ImageMagick 7 and its HEIC (libheif) delegate
available on PATH.

```sh
flutter test --dart-define=TEST_HEIF_LINUX_DECODER=true test/utils/heif_upload_test.dart
```

On Linux without `magick`, run the same file with
`--dart-define=TEST_HEIF_NO_DECODER=true` to check failed-draft recovery.
