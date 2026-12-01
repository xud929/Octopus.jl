# MAD-X scalar expression semantics

The standalone importer evaluates a bounded MAD-X scalar language, not Julia
syntax. A source expression and the native knob expression emitted from it
must have the same numerical meaning even when the languages group operators
differently. This note records the 5.09.03 source and executable checks made
while integrating the translator.

MAD-X groups consecutive exponentiations from the left: `2^3^2` is 64,
whereas Julia groups them from the right and obtains 512. Unary minus binds
outside exponentiation: `-2^3^2` is -64. The source parser builds the MAD-X
tree; native knob serialization must retain its parentheses. Explicit
parentheses continue to control grouping, so `2^(3^2)` is 512.

The source constants are owned by `src/mad_dict.c` in MAD-X 5.09.03. In
particular, `degrad` means **180/pi**, and `raddeg` means **pi/180**. Guessing
from the names reverses physical angle conversions. Euler's constant and the
published electromagnetic and mass constants are source-language builtins,
not undefined user scalars that may become zero. The importer keeps their
versioned values separately from Octopus's physical constants.
The pinned release reports the scalar `version` as 50902 while its engine
banner identifies 5.09.03; the oracle preserves that measured source value.

The accepted scalar functions use their unary source form. Unsupported
functions, ambiguous multi-argument forms, `**` and an unparenthesized
negative exponent are refused rather than assigned Julia's interpretation.
Julia-only `min`/`max` remain available in the native knob grammar for derived
conversion formulas; accepting a native operation does not make it a MAD-X
source function.

`validation/generate_madx_expression_reference.py` regenerates the independent
reference from an official source checkout and a live MAD-X engine. Constant
and function names are derived from the source; numerical values come from
MAD-X, not the importer. The ordinary suite reads the committed TOML without
MAD-X or Python. Its set comparison prevents a builtin or accepted function
from silently falling into a different language, and native field/knob
checks verify the constants and grouping at their consumer. The emitted
Julia round trip repeats a left-associated live power before and after a
knob retune, so Julia's own right association cannot silently replace it.
