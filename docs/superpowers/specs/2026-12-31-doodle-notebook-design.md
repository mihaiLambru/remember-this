# Design: aspect de caiet cu doodle-uri (Mac + Android)

## Context
Ambele aplicații foloseau aspectul implicit de sistem. Le vrei ca pe un caiet
personal, desenat de mână. Se schimbă doar aspectul, nu și funcțiile.

**Nu intră acum:** protocolul, pairing-ul, stocarea, scurtăturile, `rt`, iOS,
animații, biblioteci noi.

## Abordări pentru aspect
- **A. Caiet cu doodle-uri (aleasă de tine):** hârtie, margine roșie, titluri și
  butoane scrise de mână, selecție cu marker. Textul copiat rămâne cu font normal.
- B. Post-it-uri și scotch: mai jucăuș, dar încap mai puține clipuri.
- C. Totul scris de mână: codul și linkurile se citesc greu.

Tot tu ai ales: ambele platforme, dark mode ca un caiet negru cu scris de cretă
și o iconiță nouă, desenată.

## Reguli
- Paleta, fonturile și regulile comune sunt în `packages/design/README.md`.
- Liniatura este separatorul dintre rânduri, nu un fundal cu pas fix: clipurile
  au înălțimi diferite și nu s-ar alinia. Liniatura plină apare doar pe pagini goale.
- Chenarele sunt desenate din cod, cu seed din ID, ca să nu se schimbe la redesenare.
- Selecția se vede și prin săgeată, nu doar prin culoare.
- Codul QR, camera, meniurile contextuale și stepper-ul rămân nedesenate.

## Structură
- `packages/design/`: fonturi, licențe, iconița ca SVG.
- Mac: `Sources/RememberThis/Design/` și `RememberThisCore/SketchGeometry.swift`.
  Fonturile ajung în bundle prin `scripts/build-app.sh`, nu ca resurse SwiftPM:
  `Bundle.module` le-ar căuta în rădăcina `.app`, unde strică semnarea.
- Android: `NotebookTheme.kt`, `NotebookComponents.kt`, `SketchGeometry.kt`.

## Verificare
- Teste automate: contururile sunt stabile și rămân în limite; contrastul
  textului este de cel puțin 4,5:1 în ambele palete.
- Manual pe Mac: `⌘⇧V` peste altă aplicație, săgeți/Enter/Esc, revenirea
  focusului, ștergerea prin swipe.
- Manual pe telefon: scanarea codului QR în dark mode și o trimitere de text.
