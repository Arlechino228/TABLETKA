# Automatizarea release-urilor TABLETKA

Workflow-ul **TABLETKA update release** din `main` înlocuiește buildul de
test Linux anterior. Snapshoturile din 8 decembrie 2026 au fost
`13235b31e0f5b74e50456cdfc9cf81d65ccac32c` pe main și
`3d57592f21e806eb91263fb8472f4b4a77cd2ab2` pe develop-windows.
La fiecare rulare, workflow-ul folosește SHA-ul de dispatch pentru main și
rezolvă o singură dată SHA-ul public develop-windows. Cele două commituri,
identificatorul rulării și hashurile pachetelor apar în proveniență.

## Solicitarea și aprobarea

1. Colegul publică modificările Windows prin procesul obișnuit al echipei
   și deschide **Actions → TABLETKA update release → Run workflow** pe
   `main`. Alege **Windows**, canalul, versiunea și, opțional, changelogul.
   GitHub cere drept de scriere pentru dispatch. Fără acest drept,
   colegul îi poate trimite responsabilului SHA-ul Windows, versiunea,
   canalul și notele, iar acesta inițiază rularea.
2. **Build and test only** lasă pachetele platformelor selectate în Actions.
   **Prepare release** verifică și o versiune disponibilă și produce
   candidatul nesemnat cu manifest, SHA256SUMS, changelog și proveniență.
   **Publish release** reface buildul, lasă candidatul pentru inspecție și
   oprește jobul `sign` la aprobarea environment-ului.
3. Reviewerul compară commiturile din sumar, rezultatele testelor și
   candidatul unsigned. Pentru o rulare **Publish release**, selectează
   **Review deployments → tabletka-release → Approve and deploy**.
   Aprobarea deblochează semnarea și, dacă aceasta trece, publicarea.
   Pentru o versiune comună se alege **Both** de la început. O versiune
   deja folosită de un release Windows nu mai poate fi adăugată ulterior
   ca release Linux de același număr.
4. Versiuni acceptate: `X.Y.Z-dev.N` pentru Development, `X.Y.Z-beta.N`
   pentru Beta și `X.Y.Z` pentru Stable. Development și Beta devin
   pre-release. Release-urile existente, inclusiv drafturile vizibile
   tokenului, și tagurile existente sunt respinse. Aceeași versiune este
   serializată între rulări. Publicarea rezervă atomic tagul, verifică
   local semnătura și pachetele, apoi încarcă fișierele în draft înainte
   de a-l face public. Dacă publicarea se oprește după rezervarea tagului,
   verifică manual tagul și draftul din acea rulare. Relansarea refuză
   suprascrierea. Folosește **Re-run all jobs** pentru o încercare nouă
   înainte de rezervarea tagului, deoarece artefactele sunt specifice
   încercării GitHub.

## Reutilizarea unui build aprobat pentru verificare

Pentru a relua pregătirea sau publicarea fără recompilare, completează
`reuse_run_id` cu ID-ul unei rulări reușite a workflow-ului de release de pe
`main` și păstrează platforma, versiunea, canalul și changelogul originale.
Sunt necesare joburile de build și test ale platformelor selectate și
candidatul nesemnat din aceeași încercare. Pipeline-ul verifică sursa prin
API-ul GitHub, descarcă artefactele după ID, reconstituie candidatul și îl
compară fișier cu fișier cu originalul. Publicarea cere în continuare
aprobarea environment-ului `tabletka-release`.

## Environment și cheia oficială

Auditul a confirmat environment-ul `tabletka-release`, regula de deployment
exclusiv pentru `main` și reviewerul `Arlechino228`. Regula activă pentru
`main` restricționează actualizarea, ștergerea și non-fast-forwards, cu
bypass permanent pentru rolul Repository admin. `prevent_self_review` era
`false`. Configurația nu impune o aprobare independentă când reviewerul
pornește și rularea. Pentru separare, activează **Prevent self-review** și
folosește un alt inițiator autorizat. Verifică și politica de bypass a
environment-ului în UI. Nu a fost vizibil un ruleset de taguri. Pentru
rezistență și la intervenții manuale, protejează tagurile de release de
actualizare și ștergere și activează **Immutable releases** dacă politica
repository-ului o permite. Nicio setare GitHub nu a fost modificată.

În **Settings → Environments → tabletka-release → Environment secrets**
configurează `TABLETKA_UPDATE_PRIVATE_KEY` cu PEM-ul PKCS#8 criptat și
`TABLETKA_UPDATE_KEY_PASSWORD` cu parola pe o singură linie. Auditul
nu a confirmat existența numelor de secrete necesare. Rulează comenzile
pe calculatorul care deține fișierul, dintr-un terminal Bash cu gh
autentificat și fără shell tracing.

```bash
(
  set +x
  set -e
  gh secret set TABLETKA_UPDATE_PRIVATE_KEY \
    --repo Arlechino228/TABLETKA --env tabletka-release \
    < "$HOME/.config/tabletka-signing/tabletka-ed25519-private.pem"
  IFS= read -rsp 'Parola cheii Ed25519: ' tabletka_release_password
  printf '\n' >&2
  test -n "$tabletka_release_password"
  printf '%s' "$tabletka_release_password" |
    gh secret set TABLETKA_UPDATE_KEY_PASSWORD \
      --repo Arlechino228/TABLETKA --env tabletka-release
)
```

Cheia publică din `data/update-public-key.hex` coincide cu cheia Windows
și validează manifestul public Linux v1.2.0-dev.2. Numai pasul de semnare
primește secretele. Acesta rulează cod verificat din SHA-ul de pe main,
tratează pachetele ca date și transmite PEM-ul și parola către OpenSSL pe
descriptori separați. Executorul de publish are permisiunea contents: write
și primește doar artefactul semnat.

## Compatibilitate și validare

- Linux compilează separat pe Manjaro și Arch x86_64. Candidatul semnat
  păstrează ABI-ul `manjaro-plasma6-v1` și numele de pachet așteptat de
  Linux v1.2.0-dev.2. Arch primește instalatorul Desktop ca artefact CI.
  Clienții actuali Linux au un singur nume fix de pachet și verifică ABI-ul,
  deci actualizarea directă pentru ambele distribuții în același release
  necesită o extindere compatibilă a selecției de asseturi.
- Linux și Windows filtrează lista de release-uri după numele pachetului
  înainte de a alege versiunea. Un release mai nou pentru cealaltă
  platformă este omis. Limita actuală este prima pagină de 100 de release-uri
  consultată de clientul Linux. Clienții verifică ulterior semnătura și
  compatibilitatea. Selecția existentă nu caută un candidat mai vechi când
  cel mai nou are numele potrivit dar un ABI incompatibil. Formatul
  păstrează schema 1 și protecția împotriva downgrade-urilor.
- Rularea Windows `48017626653` se oprea la descărcarea libunistring.
  În `48055267282`, libunistring s-a compilat după preîncărcarea arhivei,
  iar bootstrapul s-a oprit ulterior la linkarea gettext 1.0-2 cu MSVC
  (LNK2001, simbolul `iconv_ostream_create`). Craft căuta cache-ul
  MinSizeRel, al cărui manifest răspundea cu HTTP 404. Workflow-ul alege
  explicit cache-ul oficial KDE 26.10, MSVC 2022 x86_64, RelWithDebInfo
  înainte de bootstrap și verifică prezența pachetelor critice. Craft
  verifică arhivele binare după hashurile din manifest. Buildul
  aplicației rămâne Release, cu CTest, smoke și pachetele Windows din
  scriptul existent. Declanșatoarele de pe develop-windows sunt păstrate.
- `cpp_poweractions` obținea 3 acțiuni din 5. Mockul returna o replică
  goală la apelurile explicite Introspect pentru Lock și Logout.
  Testul folosește o conexiune D-Bus proprie pentru mock și răspunde cu
  XML-ul introspecției. Aserțiunea și testul rămân active.
- Validarea nativă Windows rămâne prima verificare după aprobarea
  publicării codului workflow. Rulează întâi **Build and test only**
  pentru **Both**, apoi **Prepare release** și inspectează proveniența.
  Testează Setup și Portable pe Windows fără un SDK preinstalat. Confirmă
  selecția din aplicațiile deja instalate înainte de prima executare în
  modul **Publish release**. Pentru prima rulare fără cheia oficială,
  folosește testele locale cu chei temporare.
