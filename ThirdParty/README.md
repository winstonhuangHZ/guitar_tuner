# Third-party material and research

- **chords-db**, Copyright (c) 2016 David Rubert and contributors,
  <https://github.com/tombatossals/chords-db>, revision
  `df06fa7b425cf5fd29485ff6591236b3557e3fac`, MIT license: see
  `chords-db/LICENSE`. `Scripts/import-chords-db.py` filters and converts the
  upstream `lib/guitar.json` into `CommunityChordData.swift`. Data is
  community contributed and mechanically screened, not independently endorsed
  by guitar teachers. The script reports rejected and accepted records.
- **Dadabe**, Copyright (c) 2026 Matt Vears,
  <https://github.com/mattvears/dadabe>, revision
  `62a50ab28c55e2cb1223891ece0cc76530983afd`, MIT license: see
  `dadabe/LICENSE`. Its fingering solver and tests informed the independent Swift
  hand-model design; no Dadabe source files are redistributed. Our model and
  constraints differ, including the check for barres crossing open strings.
