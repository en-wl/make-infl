## Overview

`make-infl` is a Perl script that automatically generates an inflection database (AGID — Automatically Generated Inflection Database). Given a word list, it produces all plausible inflected forms for each word (plurals, past tense, -ing forms, comparatives, etc.) and validates them against the word list.

**Invocation:** `./make-infl wl.txt infl.txt` (optional 3rd arg: a POS file, defaults to `/dev/null`)

## Input Files

| File | Purpose |
|------|---------|
| `wl.txt` (arg 1) | Master word list — one word per line. Used both as the source of base words and as a filter to validate generated inflections. |
| `infl.txt` (arg 2) | Output file for results. |
| `/dev/null` or POS file (arg 3) | Part-of-speech data (tab-separated: `word\tPOStags`). POS tags like `V`, `N`, `A`, `t`, `i`, `v` guide which inflection types to try. |
| `irregular` | Irregular inflections (e.g., `abide v: abode, abided 1`). Two formats: lowercase pos (e.g., `v`, `pN`) stores parsed inflection lists; uppercase pos (e.g., `V`, `A`) stores raw output lines to print verbatim. |
| `variant` | Known variant spellings with optional level (e.g., `abaci`, `ageing`, `alkalis 0.1`). Used to assign variant levels to generated forms. |
| `dontuse` | Words to discard as inflection candidates when multiple options exist (e.g., `earring`, `peter` — real words that happen to look like inflections). |
| `prefixes` | Common prefixes (`un`, `re`, `over`, `out`, etc.). |
| `suffixes` | Common suffixes (`bus`, `men`). Used with prefixes to handle compound words with irregular endings. |

## Processing Pipeline

### Phase 1: Load data

1. Read `wl.txt` into `%word` hash — every word gets an entry.
2. Read POS file, appending POS tags to `%word{word}` values.
3. Read `variant`, `irregular`, `dontuse`, `prefixes`, `suffixes` into their respective hashes.

### Phase 2: Generate inflections

Iterates over every word in `%word` and attempts three inflection types:

#### `try_V` — Verb inflections
Generates three forms and validates each against `%word`:
- **Past tense / past participle** (`ed()`) — order 0
- **Present participle** (`ing()`) — order 2
- **3rd person singular** (`plural_verb()`) — order 3

If all 3 forms are found in the word list (`$inflections_c == 3`):
- If the word has a verb POS tag → output as `V`
- Otherwise if word is long enough → output as `V?` (guessed verb)

#### `try_N` — Noun inflections
Generates one form:
- **Plural** (`plural_noun()`) — order 0

If the plural is found in the word list → output as `N` or `N?`.

#### `try_A` — Adjective/adverb inflections
Generates two forms:
- **Comparative** (`er()`) — order 0
- **Superlative** (`est()`) — order 1

If both are found → output as `A` or `A?`.

### Phase 3: Recovery pass

After the initial pass, the script re-reads both `infl.txt` and `infl.txt-notin` (words whose inflections weren't all found). It then promotes some `-notin` entries back into the main output if:
- The base word isn't already present as an inflected form of another word
- For adjectives: the word has at most 2 vowel groups (filtering out long words unlikely to be adjectives)

### Phase 4: Write updated variant file

Outputs `variant.new` — the variant file with redundant entries removed (detected during processing via `lookup_variant`).

## Inflection Generation Rules

Each generator (e.g., `ed()`, `ing()`, `plural()`) works the same way:

1. **Apply the primary rule** using a chain of regex substitutions (first match wins):
   - Handle `-e` endings, consonant-`y` endings, vowel-consonant doubling, `-c`→`-ck`, default suffix
2. **Store the primary result** as `@a[0]`
3. **Try irregular suffix decomposition** (`try_irregular_suffix`): splits the word into prefix+suffix, looks up the suffix in `%special` (irregular data), and prepends the prefix to those forms.
4. **Try additional alternative forms**: each alternative gets annotation markers appended.
5. **Try vowel-consonant doubling alternatives** (`try_volcon2`): handles words where doubling the final consonant is optional (e.g., British vs American: "travelled" vs "traveled").

## Annotation Markers

Generated inflection candidates carry annotation characters that encode confidence:

| Marker | Meaning |
|--------|---------|
| `~` | Slight chance this is correct (one `~` = somewhat unlikely, `~~` = very unlikely) |
| `<` | Good chance but not certain |
| `!` | Likely an inflection of a *similar* word (e.g., one ending in `-e`) rather than this word |
| `?` | Word not in word list but would be considered valid if it were |

## Variant Level Assignment (`separate0`)

This is the core ranking logic. For each inflection slot (e.g., past tense), when multiple candidates exist:

1. **Remove `dontuse` words** from candidates (unless their level was pre-set by `irregular`).
2. **Look up each candidate in `variant` hash** — including compound decomposition (e.g., if "unfreezing" isn't in variant but "freezing" is, use that level).
3. **Assign levels based on markers**: `~~` → level 1, then `~` → level 1, then `<` → level 1.
4. **Correct invalid states** using a truth-table approach: ensures every inflection slot has at least one level-0 (preferred) entry, promoting or demoting as needed.

## Compound Word Handling (`compound_find`)

For words not directly in `irregular` or `variant`, the script tries to decompose them. It scans all possible split points (minimum 3 chars suffix, 2 chars prefix), checking if:
- The suffix exists in the relevant lookup (irregular forms or variants)
- The prefix exists in `%word` or `%prefix`

If found, it applies the suffix's irregular forms with the prefix prepended. Confidence is reduced (via `~` markers) if the prefix or suffix is short and not in the known prefix/suffix lists.

## Output Format

Each output line looks like:
```
word POS: form1, form2 1 | form3 | form4
```

Where `|` separates inflection slots (e.g., past | past participle | -ing | -s for verbs), `,` separates alternatives within a slot, and the number after a form is its variant level (0 = preferred, omitted; 1 = less preferred; 2 = rare/archaic).
