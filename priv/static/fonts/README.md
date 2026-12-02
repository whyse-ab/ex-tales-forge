# Fonts of the Living Manuscript skin

Self-hosted, loaded only by `assets/css/manuscript.css` (the `ui-manuscript`
play page skin). No CDN. Both families are licensed under the SIL Open Font
License 1.1; the licence texts are next to the files
(`OFL-EBGaramond.txt`, `OFL-CormorantSC.txt`). Neither declares a Reserved
Font Name.

| File | Family | Source |
| --- | --- | --- |
| `EBGaramond-latin.woff2` | EB Garamond, regular, weight 400-600 | google/fonts `ofl/ebgaramond/EBGaramond[wght].ttf` |
| `EBGaramond-Italic-latin.woff2` | EB Garamond, italic, weight 400-600 | google/fonts `ofl/ebgaramond/EBGaramond-Italic[wght].ttf` |
| `CormorantSC-Regular-latin.woff2` | Cormorant SC, regular | google/fonts `ofl/cormorantsc/CormorantSC-Regular.ttf` |

Made on 2026-12-02 with fonttools (`pyftsubset`, woff2): the variable fonts
cut to the weight range 400-600 (`fontTools.varLib.instancer`), every file
subset to Latin (`U+0000-00FF,U+0131,U+0152-0153,U+02BB-02BC,U+02C6,U+02DA,
U+02DC,U+2000-206F,U+2074,U+20AC,U+2122,U+2191,U+2193,U+2212,U+2215,U+FEFF,
U+FFFD`; Cormorant SC also keeps U+2766, the fleuron of the scene break) with the layout features kern, liga, calt (and onum, lnum for EB
Garamond). The browser fetches a file only when a `.ui-manuscript` page
uses it, so a player with the skin off downloads none of them.
