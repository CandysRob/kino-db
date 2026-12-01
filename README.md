# Kinoprojekt

Kino veebirakendus: filmid, saalid ja istekohad, seansid, piletite broneerimine, kasutajad, arvustused ja uudised.

- **Andmebaas:** MariaDB (sobib ka MySQL)
- **Struktuur:** [`project.sql`](project.sql)

## Andmebaasi struktuur lühidalt

| Tabel | Sisu |
|---|---|
| `users` | Kasutajad: nimi, e-post (unikaalne), parooli räsi, **sünnikuupäev** (mitte vanus), roll `customer`/`admin` |
| `movies`, `genres`, `movie_genres` | Filmid ja žanrid (mitu-mitmele) |
| `people`, `movie_people` | Režissöörid ja näitlejad |
| `halls`, `seats` | Saalid ja istekohad (rida + koht on saali piires unikaalne) |
| `screenings` | Seanss = film + saal + algusaeg + baashind |
| `ticket_types` | Täispilet, õpilane, pensionär jne (soodustuse %) |
| `bookings` | Ost/broneering; `user_id` võib olla `NULL` (külalisost), siis kasutatakse `customer_email`-i |
| `tickets` | Üks istekoht ühel seansil; `unique (screening_id, seat_id)` välistab topeltmüügi |
| `reviews` | Kasutaja hinnang filmile 1–5, üks arvustus filmi kohta |
| `news` | Uudised; `published_at = NULL` tähendab mustandit |

Valikud, millega backend peab arvestama:

- `bookings.user_id` võib olla `NULL` – külaline saab osta ilma kontota.
- `news.author_id` muutub `NULL`-iks, kui autor kustutatakse – uudis jääb alles.
- Andmebaas ei kontrolli, et pileti istekoht asub seansi saalis. Selle kontrolli teeb backend.
- Broneeringu tühistamisel tuleb piletid kustutada, muidu jääb koht kinni.
- Hinnad on `DECIMAL(8,2)`, mitte `FLOAT`.

---

# Backendi keel, ORM ja raamistik

## Valitud keel: TypeScript (Node.js)

Miks just see:

- Frontend tuleb nagunii JavaScriptis, nii saab kogu projekti teha ühes keeles ja jagada tüüpe (nt `Movie`, `Screening`) frontendi ja backendi vahel.
- Tunnis kasutasime Prismat, mis on TypeScripti ORM, nii et algus on juba tuttav.
- TypeScripti tüübid leiavad paljud vead (vale väljanimi, unustatud `null`-kontroll) üles juba enne käivitamist. Minu skeemis on mitu nullable välja, nii et see on päris kasulik.
- Node.js ökosüsteemis on MariaDB/MySQL jaoks palju valmis teeke ja dokumentatsiooni.

Minu jaoks on kõige olulisem küsimus see, et **SQL on juba enne valmis** (`project.sql`). Seega peab ORM oskama olemasolevast andmebaasist struktuuri sisse lugeda (introspection) ja pärast seda migratsioonidega edasi minna.

## Variandid

### 1. Prisma + Express

**Prisma** on ORM, kus struktuur kirjeldatakse eraldi failis `schema.prisma`. Sellest genereeritakse täielikult tüübitud klient (`prisma.movie.findMany(...)`). **Express** on minimalistlik ja levinuim Node.js veebiraamistik REST API jaoks.

**Plussid minu projekti jaoks:**
- `prisma db pull` loeb minu olemasoleva MariaDB skeemi sisse ja teeb sellest `schema.prisma`. Käsitsi midagi ümber kirjutama ei pea.
- Toetab MySQL-i ja MariaDB-d ametlikult.
- Liittabelid `movie_genres` ja `movie_people` (liitprimaarvõti) tulevad sisse kui `@@id([...])` ja seosed saab otse kätte: `include: { genres: true }`.
- `enum`-väljad (`role`, `status`, `format`, `age_rating`) muutuvad TypeScripti enum'iteks. Valet staatust ei saa kogemata kirjutada.
- Nullable väljad (`user_id`, `published_at`, `birth_date`) on tüübis `T | null`, nii et TypeScript sunnib `null`-iga arvestama.
- Topeltbroneeringu korral annab `unique (screening_id, seat_id)` rikkumine kindla veakoodi `P2002`. Selle saab püüda ja vastata „koht on juba võetud“. Broneeringu ja piletite loomise saab panna ühte tehingusse (`prisma.$transaction`).
- Migratsioonid: pärast `db pull`-i saab olemasoleva skeemi märkida algseisuks (*baseline*). Edaspidi muudan `schema.prisma`-t ja `prisma migrate dev` teeb SQL-migratsiooni ise.
- Väga hea dokumentatsioon, suur kogukond, tunnist tuttav. Õppimise lävi on minu jaoks kõige madalam.

**Miinused minu projekti jaoks:**
- `age_rating` väärtused nagu `MS-6` ja `K-12` ei sobi Prisma enum'i nimedeks (sidekriips). `db pull` teeb neist `MS_6` koos `@map("MS-6")`. See töötab, aga koodis on nimed natuke teistsugused.
- `CHECK`-piiranguid (`rating between 1 and 5`, `price >= 0`) Prisma skeem ei kirjelda. Andmebaasis need jäävad alles, aga sama kontroll tuleb teha ka backendis (nt Zodiga).
- Keerulisemad päringud, nt „vabad kohad seansil“, on mugavamad toores SQL-is (`prisma.$queryRaw`). Seda tuleb paar korda teha.
- Lisatööriist ja koodigeneratsioon (`prisma generate`) tähendab veidi rohkem seadistamist kui tavaline SQL-teek.

### 2. Drizzle ORM + Express (või Hono)

**Drizzle** on kerge TypeScripti ORM, mille päringud näevad välja peaaegu nagu SQL (`db.select().from(movies).where(...)`). Skeem kirjeldatakse TypeScripti failis.

**Plussid minu projekti jaoks:**
- `drizzle-kit pull` loeb samuti olemasoleva MySQL/MariaDB andmebaasi sisse ja genereerib skeemi TypeScriptis.
- Päringud on SQL-ilähedased. Kuna mõtlesin struktuuri SQL-is välja, on keerulisemad päringud (vabad kohad, seansid kuupäeva järgi koos filmi ja saaliga) loogilised kirjutada ja tüübid on ikkagi õiged.
- Väga kerge, koodigeneratsiooni ei ole. Ühildub hästi `mysql2` draiveriga.
- Migratsioonid: `drizzle-kit generate` teeb skeemi muudatusest SQL-faili, mida saab enne käivitamist üle vaadata.

**Miinused minu projekti jaoks:**
- Noorem projekt, API muutub kiiremini. Dokumentatsioon ja vastused internetis on õhemad kui Prismal.
- MariaDB-d toetatakse MySQL-i dialekti kaudu, mitte eraldi. Erinevusi (nt `current_timestamp()` vaikeväärtused, `CHECK`) võib introspection'is tulla.
- Seoste jaoks tuleb lisaks tabelitele eraldi kirjeldada `relations`. 13 tabeli juures on seda päris palju.
- Tunnis seda ei olnud, nii et õppimise lävi on kõrgem.

### 3. Sequelize + Express

**Sequelize** on vanim ja üks levinumaid Node.js ORM-e (Active Record stiilis mudelid: `Movie.findAll()`).

**Plussid minu projekti jaoks:**
- Toetab MariaDB-d eraldi dialektina (`dialect: 'mariadb'`).
- Väga palju näiteid ja Stack Overflow vastuseid, sest on olnud kasutusel üle kümne aasta.
- `sequelize-cli` migratsioonid on lihtsad JS-failid, kus kõik muudatused on näha.

**Miinused minu projekti jaoks:**
- Olemasolevast andmebaasist sisselugemine ei ole sisse ehitatud. Selleks on vaja kolmanda osapoole tööriista (`sequelize-auto`) ja tulemust tuleb käsitsi parandada.
- TypeScripti tugi on hiljem juurde lisatud ja kohmakas. Mudelite tüübid tuleb sageli kaks korda kirjeldada, nii et `null`-väljade eelis kaob.
- Migratsioone ei genereerita mudelist, iga muudatus tuleb käsitsi kirjutada. Siis tuleb mudel ja migratsioon käsitsi sünkroonis hoida.

### 4. NestJS + TypeORM

**NestJS** on suur, Angulari-laadse struktuuriga raamistik (moodulid, kontrollerid, teenused, sõltuvuste süstimine). **TypeORM** kirjeldab tabelid dekoraatoritega klassides (`@Entity()`, `@Column()`).

**Plussid minu projekti jaoks:**
- Väga selge struktuur: iga osa (filmid, seansid, broneeringud, uudised) on oma moodul.
- Sisseehitatud valideerimine, autentimine (guards) ja Swaggeri dokumentatsioon API-le.
- TypeORM toetab MariaDB-d ja MySQL-i ning oskab migratsioone entiteetidest genereerida.

**Miinused minu projekti jaoks:**
- Olemasolevast andmebaasist entiteetide genereerimine käib kolmanda osapoole tööriistaga (`typeorm-model-generator`), mida hooldatakse vähe.
- NestJS-is on palju uusi mõisteid (dekoraatorid, DI, moodulid). Kinoprojekti suuruse juures kuluks rohkem aega raamistiku õppimisele kui kino tegemisele.
- TypeORM-i tüübid ei ole päringute tulemuste osas nii täpsed kui Prismal või Drizzle'il.
- Selle suurusega projekti jaoks liiga võimas.

## Kokkuvõtlik võrdlus

| | Prisma + Express | Drizzle + Express | Sequelize + Express | NestJS + TypeORM |
|---|---|---|---|---|
| MariaDB / MySQL tugi | ✅ | ✅ (MySQL dialekt) | ✅ eraldi MariaDB dialekt | ✅ |
| Olemasolevast DB-st sisse lugemine | ✅ `db pull` | ✅ `drizzle-kit pull` | ⚠️ välise tööriistaga | ⚠️ välise tööriistaga |
| Migratsioonid | genereeritakse skeemist | genereeritakse skeemist | käsitsi | genereeritakse entiteetidest |
| TypeScripti tüübid | väga head | väga head | nõrgad | keskmised |
| Dokumentatsioon / kogukond | väga hea | hea, kasvab | suur, aga vanem | hea |
| Õppimise lävi | madal (tunnist tuttav) | keskmine | madal–keskmine | kõrge |
| Sobib projekti suurusega | ✅ | ✅ | ✅ | ❌ liiga suur |

## Valik: Prisma + Express

Kinoprojekti jaoks valin **Prisma + Expressi**.

1. **SQL on juba olemas.** `prisma db pull` loeb `project.sql` järgi tehtud andmebaasi ühe käsuga sisse, kaasa arvatud liittabelid, enum'id ja nullable väljad. Sequelize ja TypeORM vajaksid selleks väliseid ja vähe hooldatud tööriistu.
2. **Edasised muudatused on lihtsad.** Pärast baseline'i muudan ainult `schema.prisma`-t ja `prisma migrate dev` teeb migratsiooni. Ei pea käsitsi SQL-i ja mudelit sünkroonis hoidma.
3. **Tüübid aitavad nullable väljadega.** Külalisostu `user_id`, uudise `published_at` ja kasutaja `birth_date` on tüübis `| null`, nii et neid ei saa kogemata unustada.
4. **Broneerimise loogika** (vaba koha kontroll, broneering ja piletid ühes tehingus, topeltmüügi püüdmine `P2002` kaudu) on Prismaga selgelt kirjutatav.
5. **Tunnist tuttav ja hästi dokumenteeritud.** Saan keskenduda kinole, mitte tööriista õppimisele.
6. **Express on piisav.** Projektis on paarkümmend REST endpoint'i. NestJS-i struktuur oleks siin ülearune. Expressiga on igast päringust lihtne aru saada.

Drizzle oli lähedane teine valik ja sobiks hästi, kui tahaksin rohkem SQL-ilähedaselt kirjutada. Praegu kaalub Prisma parem dokumentatsioon ja tuttavus üles.

### Esimesed sammud

```bash
npm init -y
npm install express @prisma/client
npm install -D prisma typescript tsx @types/express @types/node
npx prisma init --datasource-provider mysql
# .env: DATABASE_URL="mysql://root:parool@localhost:3306/kino"
npx prisma db pull        # loeb olemasoleva skeemi sisse
npx prisma generate       # genereerib tüübitud kliendi

# Olemasolev skeem märgitakse algseisuks (baseline)
mkdir -p prisma/migrations/0_init
npx prisma migrate diff --from-empty --to-schema-datamodel prisma/schema.prisma --script > prisma/migrations/0_init/migration.sql
npx prisma migrate resolve --applied 0_init
```

> Märkus: Prisma uuemates versioonides (7+) kasutatakse MariaDB/MySQL-iga draiveri adapterit (`@prisma/adapter-mariadb`) ja seadistus on failis `prisma.config.ts`. Täpsed käsud on [Prisma dokumentatsioonis](https://www.prisma.io/docs).
