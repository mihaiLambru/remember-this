# Design: aplicația iOS

## Context
`apps/ios` era un placeholder care nu compila și vorbea un protocol vechi. Vrei
pe iPhone ce ai deja pe Android, plus trimiterea textului copiat.

**Nu intră acum:** imagini și fișiere, Shortcuts, Mac → iPhone, adrese scrise de
mână sau Tailscale, TestFlight/App Store, schimbări de protocol.

## Ce ai ales
- **Trimitere:** din meniul Share și printr-un buton de lipire în aplicație.
- **Rețea:** doar cea locală; Mac-ul este găsit prin Bonjour.
- **Instalare:** din Xcode, cu Apple ID gratuit. Aplicația expiră la 7 zile;
  reinstalată peste cea veche, păstrează împerecherile.

## Abordări
- **A. SwiftUI nativ, cu cod comun cu Mac-ul (aleasă):** protocolul, clientul și
  designul există o singură dată, iar clientul se testează cu receptorul real.
- B. SwiftUI cu cod propriu: independent de Mac, dar repetă protocolul și verificările.
- C. Kotlin Multiplatform sau alt cadru comun cu Android: Share și Keychain cer
  oricum cod nativ, iar aplicația e prea mică pentru încă un set de unelte.

## Structură
- `apps/macos/Package.swift` are două biblioteci folosite și de iOS:
  `RememberThisClient` (cod QR, TLS, împerechere, trimitere, Bonjour) și
  `RememberThisDesign` (paletă, fonturi, contururi, comune cu Mac-ul).
- `apps/ios/RememberThisIOS`: aplicația, extensia `RememberThisShare` și `Shared/`
  pentru ce folosesc amândouă.

## Reguli
- Pin-ul TLS este verificat în handshake, înainte de orice mesaj. Semnăturile
  Mac-ului sunt verificate. Fiecare răspuns are un termen de 10 secunde.
- Textul pleacă doar după o atingere a ta: în Share alegi Mac-ul, în aplicație
  atingi „Paste” de pe cardul lui.
- „Paste” este butonul de sistem: citește clipboard-ul fără să întrebe de fiecare
  dată, dar textul și forma lui nu pot fi schimbate.
- Identitatea și împerecherile stau într-un singur element Keychain, comun cu
  extensia și doar pe acest iPhone. O eroare la citire nu creează altă identitate.
- Permisiunea pentru rețeaua locală este cerută abia când există un Mac de căutat.

## Verificare
- Automat: codul QR, pin-ul, anunțul Bonjour, limita de 1 MiB, textul primit din
  alte aplicații. În CI, clientul vorbește cu receptorul real de pe Mac.
- Manual pe iPhone, pentru că simulatorul nu le are: camera, permisiunea pentru
  rețeaua locală, Share din Safari și Notes, Mac oprit și revenit, repornirea
  telefonului.
