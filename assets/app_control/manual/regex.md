# Assistant replacement rules
Choose the user and/or assistant scope. A visual-only rule changes display, a replace-only rule changes text prepared for the model. The two modes are mutually exclusive. Displayed replacements pass through normal message rendering and use its HTML subset.
Example: match `STATUS: (.+)` and replace with `<b>$1</b>`.
See `kelivo assistant regex --help` and `kelivo help rendering html`.
