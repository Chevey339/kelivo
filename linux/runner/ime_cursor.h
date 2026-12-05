#ifndef RUNNER_IME_CURSOR_H_
#define RUNNER_IME_CURSOR_H_

#include <flutter_linux/flutter_linux.h>

// Positions the active GTK input method before the first preedit update.
void register_ime_cursor(FlView* view);

#endif  // RUNNER_IME_CURSOR_H_
