# Design: CLI `rt` pentru Linux (Ubuntu)

## Context
Vrei să trimiți text din Ubuntu în clipboard-ul Mac-ului: `rt <text>` sau `cat .env | rt`, după `rt connect <ip>`, atât în LAN, cât și prin Tailscale. Azi receptorul de pe Mac ascultă pe un port aleator, refuză adresele 100.x și se împerechează doar prin QR.

**Succes:** după o singură împerechere, comanda trimite textul fără alte întrebări, iar el apare în clipboard-ul Mac-ului, inclusiv după repornirea aplicației.

**Nu intră acum:** fișiere și imagini, trimitere Mac → Linux, mai multe Mac-uri, pachet `.deb`, revocare din Mac, acces direct din internet (fără VPN).

## Limbajul CLI-ului
- **Go (ales de tine):** un binar de copiat, fără pachete pe mașina țintă.
- Python: nimic de compilat, dar cere biblioteci pe fiecare mașină.
- Rust sau Node: mai mult de întreținut, respectiv runtime necesar pe țintă.

## Abordări pentru împerechere
- **A. Cod copiat ca text (aleasă de tine):** refolosește protocolul existent; codul e lung și expiră în 5 minute.
- B. Cod de 6 cifre: ușor de tastat, dar cere un mecanism criptografic nou.
- C. Aprobare pe Mac cu amprentă: fără copiere, dar flux nou de protocol.

## Comportament
```
rt connect 100.x.y.z[:port]   # cere codul (input ascuns), împerechează
rt salut lume                 # trimite "salut lume"
cat .env | rt                 # trimite stdin exact, cu newline-uri
rt -- connect                 # trimite literal cuvântul "connect"
```
- Dacă există argumente, stdin e ignorat. Fără argumente și fără pipe: ajutor.
- Succes: o linie scurtă pe stderr, exit 0. Eroare: mesaj clar, exit diferit de 0.
- Refuzate local: text gol, non-UTF-8, mesaj peste 1 MiB.
- Un singur Mac împerecheat; un nou `connect` reușit îl înlocuiește. Dacă se schimbă IP-ul, împerechezi din nou.
- Pe Mac, fereastra cu codul QR trebuie să rămână deschisă până se termină `connect` (închiderea ei anulează codul).

## Modificări pe Mac (`apps/macos`)
1. **Port fix 47653** în `Pairing/LocalReceiver.swift`; dacă e ocupat, statusul arată eroarea. Android folosește portul din Bonjour, deci nu e afectat în cod.
2. **Acceptă 100.64.0.0/10:** mut `isLANPeer` într-o funcție pură în `RememberThisCore`, cu teste. Adresele `fd…` (IPv6 Tailscale) trec deja.
3. **Buton „Copy pairing code”** în `Pairing/PairingQRCodeView.swift`; `PairingInvitationManager` păstrează și URI-ul. Codul e marcat `org.nspasteboard.ConcealedType`, iar `Platform/SystemPasteboardClient.readContent()` ignoră acest tip, ca secretul să nu ajungă în istoric. Efect: nici alte conținuturi marcate așa (ex. din manageri de parole) nu vor mai fi salvate.

## CLI (`apps/linux`, Go)
- Un singur binar static (`CGO_ENABLED=0`) pentru arm64 și x86-64; pe mașina unde rulează nu se instalează nimic.
- Dependențe la compilare: `github.com/coder/websocket`, `google.golang.org/protobuf`, `golang.org/x/term`.
- Cod Protobuf generat din `packages/protocol/*.proto` și comis, ca la Swift (`scripts/generate-protocol.sh`).
- Pachete: `cmd/rt` (argumente, mesaje), `internal/store` (identitate Ed25519, device ID, Mac împerecheat în `~/.config/remember-this/`, director 0700, fișiere 0600), `internal/client` (TLS și protocol), `internal/invitation` (citirea codului).
- `install.sh`: compilează și pune binarul în `~/.local/bin/rt`.
- **Protocol:** același ca `TransferClient.kt`: `/v2/pair` și `/v2/transfer`, subprotocol `rememberthis.v2`, header `X-Remember-This-Path`, fără compresie.
- Semnăturile urmează **codul**, nu `discovery.md` (care descrie prefixe de domeniu neimplementate).
- **Securitate:** TLS 1.3; amprenta SPKI din cod e verificată înainte de orice mesaj; semnăturile Mac-ului sunt verificate; există timeout la conectare și răspuns. IP-ul tastat doar spune unde să caute; încrederea vine din cod.

## Documentație și CI
- Actualizez `README.md`, `docs/` și `packages/protocol/{discovery,security}.md`. Regula „fără împerechere prin IP manual” și „doar LAN” se schimbă explicit: LAN sau VPN privat.
- Job Linux în `.github/workflows/ci.yml` (`go vet`, `go test`, compilare arm64 și x86-64).

## De știut: `.env`
Textul trimis intră în clipboard și, ca textul de pe telefon, în istoricul Mac-ului, **necriptat pe disc**. În această versiune las comportamentul așa. Dacă vrei un mod care să nu salveze în istoric (ex. `rt --secret`), spune-mi: cere un câmp nou în protocol.

## Verificare
- Pe Ubuntu: `go test ./...` cu un receptor fals care reproduce `LocalReceiver.swift`: împerechere, trimitere, pipe, amprentă greșită, semnătură greșită, cod expirat, limită de mărime.
- Pe Mac: `swift test`, `swift run RememberThisUnitTests`, `bash scripts/build-app.sh`. Aici nu există Swift, deci partea de Mac se verifică în CI sau pe Mac-ul tău.
- Manual, cap la cap (receptorul fals nu garantează compatibilitatea): `rt connect` și `cat fișier | rt` prin LAN și prin Tailscale, apoi din nou după repornirea aplicației; verificat că Android trimite în continuare și codul copiat nu apare în istoric.
- Go și `protoc` sunt necesare doar pe mașina de dezvoltare.
