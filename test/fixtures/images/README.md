`markdown_wallpaper.jpg` is the unchanged `bg/sat.jpg` from the supplied
`kelivo-md-bg` visual reference (the prototype credits picsum.photos).
It is used only by deterministic widget goldens, not bundled as an app asset.

`pair.heic` and `grid.heic` are synthetic blue and yellow halves, 192×96
pixels, encoded with heif-enc as one image and as two 96×96 tiles respectively.
To exercise the Linux decoder with a grid-capable FFmpeg on PATH, run
`flutter test --dart-define=TEST_HEIF_FFMPEG=true test/utils/heif_upload_test.dart`.
